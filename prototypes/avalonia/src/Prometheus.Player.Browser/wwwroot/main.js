import { dotnet } from "./_framework/dotnet.js";
import * as platform from "./platform.js";

// Keeps every file, so that the app also opens offline. Written by build.py, so it is missing in a plain debug run.
navigator.serviceWorker?.register("service-worker.js", { updateViaCache: "none" }).catch(problem => console.warn(problem));

try {
    const runtime = await dotnet.create();
    runtime.setModuleImports("platform", platform);
    const config = runtime.getConfig();
    globalThis.prometheus = (await runtime.getAssemblyExports(config.mainAssemblyName)).Prometheus.Player.Browser.Inspector;
    await runtime.runMain(config.mainAssemblyName, []);
    document.getElementById("loading").remove();
    performance.mark("started");
} catch (problem) {
    document.getElementById("loading").textContent = `The game could not start. ${problem}`;
    throw problem;
}
