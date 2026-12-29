/// How roles are given to people.
///
/// Every phone works this out for itself, and so do the Android app and the
/// website, so the result has to be the same everywhere. Their version is
/// lib/utils/chore_assigner.dart, and the tests compare the two.
public enum Algorithm: String, Codable, CaseIterable, Sendable {
    case rotating, fixed, random
}

struct Rota {
    let algorithm: Algorithm

    /// In the order of their slots. The server's ids, as names are not unique.
    let people: [String]

    /// In the order set up in the apartment.
    let roles: [String]

    /// For how many weeks nobody gets the same role again.
    let noRepeatWindow: Int

    /// For each of the first `count` weeks of a year, who has which roles.
    func weeks(_ count: Int) -> [[String: [String]]] {
        guard !people.isEmpty, !roles.isEmpty, count > 0 else { return Array(repeating: [:], count: max(count, 0)) }
        let holders =
            switch algorithm {
            case .rotating: rotating(count)
            case .fixed: Array(repeating: inOrder(people), count: count)
            case .random: (1...count).map { inOrder(people.shuffledLikeDart(seed: UInt64($0))) }
            }
        return holders.map { holders in
            var result: [String: [String]] = [:]
            for (role, person) in zip(roles, holders) { result[person, default: []].append(role) }
            return result
        }
    }

    private func inOrder(_ people: [String]) -> [String] {
        roles.indices.map { people[$0 % people.count] }
    }

    /// Everybody moves on by one each week. Nobody gets a second role while
    /// somebody else has none. Whoever has had fewer roles so far goes first,
    /// then whoever has had this one less often. Each week depends on all before
    /// it, so this always starts with the first.
    private func rotating(_ count: Int) -> [[String]] {
        let none = Array(repeating: 0, count: people.count)
        var had = none
        var hadRole = Array(repeating: none, count: roles.count)
        var weeks: [[Int]] = []
        for week in 1...count {
            let recent = weeks.suffix(max(noRepeatWindow, 0))
            var thisWeek = none
            weeks.append(roles.indices.map { role in
                let fewest = thisWeek.min()
                let free = people.indices.filter { thisWeek[$0] == fewest }
                let rested = free.filter { person in !recent.contains { $0[role] == person } }
                let pool = rested.isEmpty ? free : rested
                let next = (role + week) % people.count
                var best = pool.contains(next) ? next : pool[0]
                for person in pool
                where (had[person], hadRole[role][person]) < (had[best], hadRole[role][best]) {
                    best = person
                }
                thisWeek[best] += 1
                had[best] += 1
                hadRole[role][best] += 1
                return best
            })
        }
        return weeks.map { $0.map { people[$0] } }
    }
}

extension Array {
    /// What `shuffle(Random(seed))` does in Dart.
    func shuffledLikeDart(seed: UInt64) -> [Element] {
        var random = DartRandom(seed: seed)
        var result = self
        for end in stride(from: count, to: 1, by: -1) {
            result.swapAt(end - 1, random.next(below: UInt64(end)))
        }
        return result
    }
}

/// The random numbers of Dart, which are always the same for the same seed.
private struct DartRandom {
    private var state: UInt64

    init(seed: UInt64) {
        var n = ~seed &+ (seed << 21)
        n ^= n >> 24
        n = n &* 265
        n ^= n >> 14
        n = n &* 21
        n ^= n >> 28
        n = n &+ (n << 31)
        state = n == 0 ? 0x5a17 : n
        for _ in 0..<4 { step() }
    }

    private mutating func step() {
        state = 0xffff_da61 &* (state & 0xffff_ffff) &+ (state >> 32)
    }

    mutating func next(below limit: UInt64) -> Int {
        if limit & (limit - 1) == 0 {
            step()
            return Int(state & 0xffff_ffff & (limit - 1))
        }
        while true {
            step()
            let number = state & 0xffff_ffff
            let result = number % limit
            if number - result + limit <= 1 << 32 { return Int(result) }
        }
    }
}
