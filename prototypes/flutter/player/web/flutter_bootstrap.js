{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  // The same drawing engine in every browser, so that a check in Edge or Chrome
  // runs the file that an iPhone gets.
  config: { canvasKitVariant: 'full' },
}).catch((error) => {
  const loading = document.querySelector('#loading p');
  if (loading) loading.textContent = `The game could not start: ${error}`;
});

// Browsers offer service workers only over HTTPS and on localhost.
navigator.serviceWorker?.register('service_worker.js');
