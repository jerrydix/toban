// The server: PocketBase as its author builds it (examples/base in its source),
// plus what the functions in pb_hooks need for signing in and cannot do safely
// on their own, see signin.go.
package main

import (
	"log"
	"net/http"
	"os"

	"ganigeorgiev.com/pocketbase/pocketbase"
	"ganigeorgiev.com/pocketbase/pocketbase/apis"
	"ganigeorgiev.com/pocketbase/pocketbase/core"
	"ganigeorgiev.com/pocketbase/pocketbase/plugins/jsvm"
	"ganigeorgiev.com/pocketbase/pocketbase/plugins/migratecmd"
	"ganigeorgiev.com/pocketbase/pocketbase/tools/hook"
)

func main() {
	app := pocketbase.New()

	// The same as in the original, so that its documentation holds here too.
	flags := app.RootCmd.PersistentFlags()
	hooks := flags.String("hooksDir", "", "the directory with the JS app hooks")
	watch := flags.Bool("hooksWatch", true, "auto restart the app on pb_hooks file change")
	pool := flags.Int("hooksPool", 15, "the total prewarm goja.Runtime instances for the JS app hooks execution")
	migrations := flags.String("migrationsDir", "", "the directory with the user defined migrations")
	automigrate := flags.Bool("automigrate", true, "enable/disable auto migrations")
	public := flags.String("publicDir", "pb_public", "the directory to serve static files")
	fallback := flags.Bool("indexFallback", true, "fallback the request to index.html on missing static path")
	// Mistakes in them come up again, and are reported, when the app starts.
	_ = app.RootCmd.ParseFlags(os.Args[1:])

	jsvm.MustRegister(app, jsvm.Config{
		OnInit:        addSignIn,
		HooksDir:      *hooks,
		HooksWatch:    *watch,
		HooksPoolSize: *pool,
		MigrationsDir: *migrations,
	})
	migratecmd.MustRegister(app, app.RootCmd, migratecmd.Config{
		TemplateLang: migratecmd.TemplateLangJS,
		Automigrate:  *automigrate,
		Dir:          *migrations,
	})
	// Left out: the command that replaces this program with the original.

	app.OnServe().Bind(&hook.Handler[*core.ServeEvent]{
		Func: func(e *core.ServeEvent) error {
			if !e.Router.HasRoute(http.MethodGet, "/{path...}") {
				e.Router.GET("/{path...}", apis.Static(os.DirFS(*public), *fallback))
			}
			return e.Next()
		},
		Priority: 999, // last, as server.pb.js may have its own
	})

	if err := app.Start(); err != nil {
		log.Fatal(err)
	}
}
