{{flutter_js}}
{{flutter_build_config}}

// tool/build_web.sh puts the fonts next to the app, so that nobody's browser
// has to ask Google for them. `flutter run` has no copies and still does.
const isDevelopment =
    _flutter.buildConfig.builds.some((b) => b.compileTarget === 'dartdevc');

// A full address: the WebAssembly version takes a relative one for an asset.
const fonts = new URL('fonts/', document.baseURI).href;

_flutter.loader.load({
  config: isDevelopment ? {} : { fontFallbackBaseUrl: fonts },
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
  },
});
