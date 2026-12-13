using Prometheus.Runner;

if (args.Length == 3) return ScriptFiles.Run(args[0], args[1], args[2], Console.Out, Console.Error);
Console.Error.WriteLine("Usage: Prometheus.Runner <pack.json> <scripts.json> <output folder>");
return 2;
