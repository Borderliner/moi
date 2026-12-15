// Reuse the same local-only HTTPS/WSS fixture on Linux as on Windows.
using System;
using System.Diagnostics;

using var server = new MoiLoopback();
var start = new ProcessStartInfo("./moi") { UseShellExecute = false };
start.ArgumentList.Add("tools");
start.ArgumentList.Add("test-network");
start.Environment["MOI_TEST_PORT"] = server.Port.ToString();
using var test = Process.Start(start);
test.WaitForExit();
if (test.ExitCode != 0 || server.Handshakes < 2)
    throw new Exception("Expected a successful probe and both HTTPS and WSS handshakes.");
Console.WriteLine("PASS HTTP, TLS and WebSocket probes");
