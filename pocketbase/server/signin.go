package main

import (
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/url"
	"time"

	"github.com/dop251/goja"
	"github.com/go-webauthn/webauthn/protocol"
	"github.com/go-webauthn/webauthn/webauthn"
	"github.com/pquerna/otp"
	"github.com/pquerna/otp/hotp"
)

// What pb_hooks/passkeys.js and codes.js know as $signIn. They decide who may do
// what and store the results; everything to do with keys and signatures happens
// here, in libraries made for it. What goes in and out is text, mostly JSON.
func addSignIn(vm *goja.Runtime) {
	err := vm.Set("$signIn", map[string]any{
		"askToCreate": askToCreate,
		"create":      create,
		"askToUse":    askToUse,
		"use":         use,
		"challengeOf": challengeOf,
		"isCode":      isCode,
	})
	if err != nil {
		panic(err)
	}
}

// question is what the browser gets, and what has to be there again, unchanged
// and unseen by anybody, to check its answer.
type question struct {
	Challenge string `json:"challenge"`
	Options   string `json:"options"`
	Session   string `json:"session"`
}

// account is a user as the library wants to see one.
type account struct {
	id, email, name string
	passkeys        []webauthn.Credential
}

func (a account) WebAuthnID() []byte                         { return []byte(a.id) }
func (a account) WebAuthnName() string                       { return a.email }
func (a account) WebAuthnDisplayName() string                { return a.name }
func (a account) WebAuthnCredentials() []webauthn.Credential { return a.passkeys }

// website sets up the library for the website that passkeys belong to.
func website(address string) (*webauthn.WebAuthn, error) {
	site, err := url.Parse(address)
	if err != nil || site.Hostname() == "" {
		return nil, errors.New("the application URL in the settings is no address")
	}
	limit := webauthn.TimeoutConfig{Enforce: true, Timeout: 5 * time.Minute, TimeoutUVD: 5 * time.Minute}
	return webauthn.New(&webauthn.Config{
		RPID:                  site.Hostname(),
		RPDisplayName:         "toban",
		RPOrigins:             []string{site.Scheme + "://" + site.Host},
		AttestationPreference: protocol.PreferNoAttestation,
		// Found by the device without an email address, and only after the user
		// has unlocked it. That makes it two steps in one.
		AuthenticatorSelection: protocol.AuthenticatorSelection{
			ResidentKey:        protocol.ResidentKeyRequirementRequired,
			RequireResidentKey: protocol.ResidentKeyRequired(),
			UserVerification:   protocol.VerificationRequired,
		},
		Timeouts: webauthn.TimeoutsConfig{Login: limit, Registration: limit},
	})
}

func newQuestion(options any, session *webauthn.SessionData) (*question, error) {
	forBrowser, err := json.Marshal(options)
	if err != nil {
		return nil, err
	}
	forUs, err := json.Marshal(session)
	if err != nil {
		return nil, err
	}
	return &question{session.Challenge, string(forBrowser), string(forUs)}, nil
}

// askToCreate starts a new passkey for somebody whose device may already have
// one of those with the ids in known.
func askToCreate(address, id, email, name string, known []string) (*question, error) {
	site, err := website(address)
	if err != nil {
		return nil, err
	}
	var exclusions []protocol.CredentialDescriptor
	for _, text := range known {
		var credential protocol.URLEncodedBase64
		if err := credential.UnmarshalJSON([]byte(`"` + text + `"`)); err != nil {
			return nil, err
		}
		exclusions = append(exclusions,
			protocol.CredentialDescriptor{Type: protocol.PublicKeyCredentialType, CredentialID: credential})
	}
	options, session, err := site.BeginRegistration(
		account{id: id, email: email, name: name}, webauthn.WithExclusions(exclusions))
	if err != nil {
		return nil, err
	}
	return newQuestion(options.Response, session)
}

// passkey is what to store of a new one.
type passkey struct {
	Credential string `json:"credential"` // its id
	Keeper     string `json:"keeper"`     // the kind of device or program (AAGUID)
	Data       string `json:"data"`       // for use
}

func create(address, session, id, answer string) (*passkey, error) {
	site, asked, err := resume(address, session)
	if err != nil {
		return nil, err
	}
	given, err := protocol.ParseCredentialCreationResponseBytes([]byte(answer))
	if err != nil {
		return nil, err
	}
	credential, err := site.CreateCredential(account{id: id}, *asked, given)
	if err != nil {
		return nil, err
	}
	// Proof of who made the device, which nobody has asked for.
	credential.Attestation = webauthn.CredentialAttestation{}
	data, err := json.Marshal(credential)
	if err != nil {
		return nil, err
	}
	return &passkey{
		Credential: protocol.URLEncodedBase64(credential.ID).String(),
		Keeper:     hex.EncodeToString(credential.Authenticator.AAGUID),
		Data:       string(data),
	}, nil
}

// askToUse asks for a passkey, whoever it belongs to.
func askToUse(address string) (*question, error) {
	site, err := website(address)
	if err != nil {
		return nil, err
	}
	options, session, err := site.BeginDiscoverableLogin()
	if err != nil {
		return nil, err
	}
	return newQuestion(options.Response, session)
}

// use checks that answer was signed with the passkey in data, which belongs to
// the user with this id. Returns what to store instead of data.
func use(address, session, id, data, answer string) (string, error) {
	site, asked, err := resume(address, session)
	if err != nil {
		return "", err
	}
	var known webauthn.Credential
	if err := json.Unmarshal([]byte(data), &known); err != nil {
		return "", err
	}
	given, err := protocol.ParseCredentialRequestResponseBytes([]byte(answer))
	if err != nil {
		return "", err
	}
	owner := func(_, _ []byte) (webauthn.User, error) {
		return account{id: id, passkeys: []webauthn.Credential{known}}, nil
	}
	_, credential, err := site.ValidatePasskeyLogin(owner, *asked, given)
	if err != nil {
		return "", err
	}
	// The library leaves this one to us.
	if credential.Authenticator.CloneWarning {
		return "", errors.New("the counter has not gone up, so there is a copy of the device")
	}
	updated, err := json.Marshal(credential)
	return string(updated), err
}

func resume(address, session string) (*webauthn.WebAuthn, *webauthn.SessionData, error) {
	site, err := website(address)
	if err != nil {
		return nil, nil, err
	}
	var asked webauthn.SessionData
	if err := json.Unmarshal([]byte(session), &asked); err != nil {
		return nil, nil, err
	}
	return site, &asked, nil
}

// challengeOf says which question somebody claims to answer. Nothing about the
// answer is checked yet.
func challengeOf(answer string) (string, error) {
	var given struct {
		Response struct {
			ClientData protocol.URLEncodedBase64 `json:"clientDataJSON"`
		} `json:"response"`
	}
	if err := json.Unmarshal([]byte(answer), &given); err != nil {
		return "", err
	}
	var client protocol.CollectedClientData
	err := json.Unmarshal(given.Response.ClientData, &client)
	return client.Challenge, err
}

// isCode checks a code from an authenticator app. step is the time in units of
// 30 seconds.
func isCode(code, secret string, step int64) bool {
	isRight, err := hotp.ValidateCustom(code, uint64(step), secret,
		hotp.ValidateOpts{Digits: otp.DigitsSix, Algorithm: otp.AlgorithmSHA1})
	return err == nil && isRight
}
