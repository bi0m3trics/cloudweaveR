using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using Microsoft.Win32;

internal static class Program
{
    private sealed class Options
    {
        internal string Action = "install";
        internal string Package;
        internal string Rscript;
        internal string Log;
        internal bool Help;
    }

    private static StreamWriter log;

    private static int Main(string[] args)
    {
        Options options;
        try { options = Parse(args); }
        catch (Exception error) { Console.Error.WriteLine(error.Message); Usage(); return 2; }
        if (options.Help) { Usage(); return 0; }
        string logPath = options.Log;
        if (String.IsNullOrWhiteSpace(logPath))
        {
            string root = Path.Combine(Environment.GetFolderPath(
                Environment.SpecialFolder.LocalApplicationData), "cloudweaverR", "logs");
            Directory.CreateDirectory(root);
            logPath = Path.Combine(root, "setup-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".log");
        }
        try
        {
            log = new StreamWriter(Path.GetFullPath(logPath), false) { AutoFlush = true };
            Write("cloudweaverR Windows Setup");
            Write("Action: " + options.Action);
            string rscript = ResolveRscript(options.Rscript);
            string smi = FindOnPath("nvidia-smi.exe") ?? @"C:\Windows\System32\nvidia-smi.exe";
            Write("Windows: " + Environment.OSVersion.VersionString);
            Write("Rscript: " + (rscript ?? "NOT FOUND"));
            Write("NVIDIA utility: " + (File.Exists(smi) ? smi : "NOT FOUND"));
            if (File.Exists(smi)) Run(smi, "--query-gpu=name,driver_version,compute_cap --format=csv,noheader", false);
            if (options.Action == "diagnose")
            {
                if (rscript != null) Run(rscript, "--version", false);
                Write("Diagnosis completed; only this diagnostic log was written.");
                return rscript != null && File.Exists(smi) ? 0 : 1;
            }
            if (rscript == null) throw new InvalidOperationException(
                "64-bit R was not found. Install the R series listed in README.md, or pass --rscript PATH.");
            string package = ResolvePackage(options.Package);
            VerifyChecksum(package);
            string bootstrap = ExtractBootstrap();
            try
            {
                string models = Path.Combine(Path.GetDirectoryName(package), "models");
                string arguments = Quote(bootstrap) + " --package " + Quote(package) +
                    " --action " + Quote(options.Action) + " --models " + Quote(models);
                int status = Run(rscript, arguments, true);
                if (status != 0) throw new InvalidOperationException(
                    "R installation returned exit status " + status + ".");
            }
            finally { try { File.Delete(bootstrap); } catch { } }
            Write("Installation completed successfully.");
            return 0;
        }
        catch (Exception error)
        {
            Write("ERROR: " + error);
            Console.Error.WriteLine("Installation failed. See " + Path.GetFullPath(logPath));
            return 1;
        }
        finally { if (log != null) log.Dispose(); }
    }

    private static Options Parse(string[] args)
    {
        Options value = new Options(); int index = 0;
        if (args.Length > 0 && !args[0].StartsWith("-")) value.Action = args[index++].ToLowerInvariant();
        if (value.Action != "install" && value.Action != "repair" && value.Action != "diagnose")
            throw new ArgumentException("Action must be install, repair, or diagnose.");
        while (index < args.Length)
        {
            string key = args[index++].ToLowerInvariant();
            if (key == "--help" || key == "-h") { value.Help = true; continue; }
            if (index == args.Length) throw new ArgumentException("Missing value after " + key);
            string item = args[index++];
            if (key == "--package") value.Package = item;
            else if (key == "--rscript") value.Rscript = item;
            else if (key == "--log") value.Log = item;
            else throw new ArgumentException("Unknown option " + key);
        }
        return value;
    }

    private static string ResolveRscript(string configured)
    {
        if (!String.IsNullOrWhiteSpace(configured) && File.Exists(configured)) return Path.GetFullPath(configured);
        List<string> candidates = new List<string>();
        string home = Environment.GetEnvironmentVariable("R_HOME");
        if (!String.IsNullOrWhiteSpace(home)) candidates.Add(Path.Combine(home, "bin", "Rscript.exe"));
        foreach (RegistryView view in new[] { RegistryView.Registry64, RegistryView.Registry32 })
        {
            try
            {
                using (RegistryKey root = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, view))
                using (RegistryKey key = root.OpenSubKey(@"SOFTWARE\R-core\R"))
                {
                    string path = key == null ? null : key.GetValue("InstallPath") as string;
                    if (!String.IsNullOrWhiteSpace(path)) candidates.Add(Path.Combine(path, "bin", "Rscript.exe"));
                }
            }
            catch { }
        }
        foreach (string root in new[] { @"C:\Program Files\R", Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "R") })
        {
            if (!Directory.Exists(root)) continue;
            candidates.AddRange(Directory.GetDirectories(root, "R-*").OrderByDescending(x => x)
                .Select(x => Path.Combine(x, "bin", "Rscript.exe")));
        }
        string onPath = FindOnPath("Rscript.exe"); if (onPath != null) candidates.Insert(0, onPath);
        return candidates.FirstOrDefault(File.Exists);
    }

    private static string ResolvePackage(string configured)
    {
        if (!String.IsNullOrWhiteSpace(configured) && File.Exists(configured)) return Path.GetFullPath(configured);
        string payload = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "payload");
        string[] files = Directory.Exists(payload) ? Directory.GetFiles(payload, "cloudweaverR_*.zip") : new string[0];
        if (files.Length == 0) throw new FileNotFoundException("No cloudweaverR binary payload was found.");
        return files.OrderByDescending(File.GetLastWriteTimeUtc).First();
    }

    private static void VerifyChecksum(string file)
    {
        string payload = Path.GetFullPath(Path.GetDirectoryName(file));
        string sums = Path.Combine(payload, "SHA256SUMS.txt");
        if (!File.Exists(sums)) throw new FileNotFoundException("Payload checksum manifest is missing.");
        bool packageFound = false;
        Write("Verifying package, models, dependencies and runtime...");
        foreach (string line in File.ReadAllLines(sums))
        {
            if (String.IsNullOrWhiteSpace(line)) continue;
            int split = line.IndexOf("  ", StringComparison.Ordinal);
            if (split != 64) throw new InvalidDataException("Invalid checksum manifest line.");
            string expected = line.Substring(0, split);
            string relative = line.Substring(split + 2);
            string target = Path.GetFullPath(Path.Combine(payload, relative.Replace('/', Path.DirectorySeparatorChar)));
            if (!target.StartsWith(payload + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("Payload path escapes its directory.");
            if (target.Equals(Path.GetFullPath(file), StringComparison.OrdinalIgnoreCase)) packageFound = true;
            using (SHA256 sha = SHA256.Create())
            using (FileStream stream = File.OpenRead(target))
            {
                string actual = BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
                if (!actual.Equals(expected, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("Payload checksum mismatch: " + relative);
            }
        }
        if (!packageFound) throw new InvalidDataException("Package is absent from SHA256SUMS.txt.");
    }

    private static string ExtractBootstrap()
    {
        string output = Path.Combine(Path.GetTempPath(), "cloudweaver-bootstrap-" + Guid.NewGuid().ToString("N") + ".R");
        using (Stream input = Assembly.GetExecutingAssembly().GetManifestResourceStream("Cloudweaver.Setup.bootstrap.R"))
        using (FileStream target = File.Create(output)) input.CopyTo(target);
        return output;
    }

    private static int Run(string executable, string arguments, bool fail)
    {
        Write("> " + executable + " " + arguments);
        Process process = new Process();
        process.StartInfo = new ProcessStartInfo(executable, arguments) { UseShellExecute = false,
            RedirectStandardOutput = true, RedirectStandardError = true, CreateNoWindow = true };
        process.OutputDataReceived += (s, e) => { if (e.Data != null) Write(e.Data); };
        process.ErrorDataReceived += (s, e) => { if (e.Data != null) Write(e.Data); };
        process.Start(); process.BeginOutputReadLine(); process.BeginErrorReadLine(); process.WaitForExit();
        if (fail && process.ExitCode != 0) throw new InvalidOperationException("Process failed with status " + process.ExitCode);
        return process.ExitCode;
    }

    private static string FindOnPath(string name)
    {
        foreach (string folder in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator))
        { try { string file = Path.Combine(folder.Trim('"'), name); if (File.Exists(file)) return file; } catch { } }
        return null;
    }
    private static string Quote(string value) { return "\"" + value.Replace("\"", "\\\"") + "\""; }
    private static void Write(string value) { Console.WriteLine(value); if (log != null) log.WriteLine(value); }
    private static void Usage() { Console.WriteLine("Cloudweaver-Setup.exe [install|repair|diagnose] [--package ZIP] [--rscript PATH] [--log PATH]"); }
}
