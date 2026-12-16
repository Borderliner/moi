// Reuse the same local-only HTTPS/WSS fixture on Linux as on Windows.
using System;
using System.Diagnostics;

using var server = new MoiLoopback();
// The Scheme runner owns the test process and the optional adb mapping.
if (args.Length == 1) {
    var path = args[0];
    System.IO.File.WriteAllText(path, server.Port.ToString());
    while (!System.IO.File.Exists(path + ".stop")) System.Threading.Thread.Sleep(50);
    System.IO.File.WriteAllText(path + ".count", server.Handshakes.ToString());
    return;
}
var start = new ProcessStartInfo("./moi") { UseShellExecute = false };
start.ArgumentList.Add("tools");
start.ArgumentList.Add("test-network");
start.Environment["MOI_TEST_PORT"] = server.Port.ToString();
using var test = Process.Start(start);
test.WaitForExit();
if (test.ExitCode != 0 || server.Handshakes < 2)
    throw new Exception("Expected a successful probe and both HTTPS and WSS handshakes.");
Console.WriteLine("PASS HTTP, TLS and WebSocket probes");
