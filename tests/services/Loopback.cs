using System;
using System.IO;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

// No HTTP.sys registration, elevation, external service or installed certificate.
public sealed class MoiLoopback : IDisposable {
    readonly TcpListener listener = new TcpListener(IPAddress.Loopback, 0);
    readonly X509Certificate2 certificate;
    int handshakes;
    public int Handshakes => handshakes;
    public int Port => ((IPEndPoint)listener.LocalEndpoint).Port;

    public MoiLoopback() {
        using (var rsa = RSA.Create(2048)) {
            var request = new CertificateRequest("CN=localhost", rsa,
                HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
            var san = new SubjectAlternativeNameBuilder();
            san.AddIpAddress(IPAddress.Loopback);
            request.CertificateExtensions.Add(san.Build());
            certificate = request.CreateSelfSigned(DateTimeOffset.Now.AddMinutes(-2),
                                                    DateTimeOffset.Now.AddHours(1));
        }
        listener.Start();
        _ = Task.Run(Accept);
    }

    async Task Accept() {
        try {
            for (;;) {
                var socket = await listener.AcceptTcpClientAsync();
                _ = Task.Run(() => Serve(socket));
            }
        } catch (ObjectDisposedException) { }
          catch (SocketException) { }
    }

    static void Write(Stream stream, string text) {
        byte[] bytes = Encoding.ASCII.GetBytes(text);
        stream.Write(bytes, 0, bytes.Length);
    }

    static string Line(Stream stream) {
        StringBuilder text = new StringBuilder();
        while (text.Length < 4096) {
            int b = stream.ReadByte();
            if (b == -1) throw new EndOfStreamException();
            if (b == '\n') return text.ToString().TrimEnd('\r');
            text.Append((char)b);
        }
        throw new IOException("line too long");
    }

    static byte[] Read(Stream stream, int length) {
        if (length < 0 || length > 65536) throw new IOException("invalid length");
        byte[] bytes = new byte[length];
        for (int i = 0; i < length;) {
            int n = stream.Read(bytes, i, length - i);
            if (n <= 0) throw new EndOfStreamException();
            i += n;
        }
        return bytes;
    }

    static async Task Echo(Stream stream, string key) {
        string accept = Convert.ToBase64String(SHA1.HashData(Encoding.ASCII.GetBytes(
            key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
        Write(stream, "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n" +
            "Connection: Upgrade\r\nSec-WebSocket-Accept: " + accept + "\r\n\r\n");
        using var ws = WebSocket.CreateFromStream(stream, true, null, TimeSpan.FromSeconds(30));
        using var timeout = new CancellationTokenSource(8000);
        var token = timeout.Token;
        byte[] chunk = new byte[8192];
        for (;;) {
            var frame = await ws.ReceiveAsync(new ArraySegment<byte>(chunk), token);
            if (frame.MessageType == WebSocketMessageType.Close) break;
            if (frame.MessageType == WebSocketMessageType.Text &&
                Encoding.UTF8.GetString(chunk, 0, frame.Count) == "finish") break;
            if (frame.MessageType == WebSocketMessageType.Text &&
                Encoding.UTF8.GetString(chunk, 0, frame.Count) == "big") {
                await ws.SendAsync(new ArraySegment<byte>(new byte[129]), WebSocketMessageType.Binary, true, token);
                continue;
            }
            // Deliberately split text across UTF-8 bytes and force reassembly.
            int first = Math.Min(1, frame.Count);
            if (first > 0) await ws.SendAsync(new ArraySegment<byte>(chunk, 0, first),
                frame.MessageType, false, token);
            await ws.SendAsync(new ArraySegment<byte>(chunk, first, frame.Count - first),
                frame.MessageType, frame.EndOfMessage, token);
        }
        await ws.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, "", token);
    }

    void Serve(TcpClient socket) {
        using (socket) {
            try {
                socket.ReceiveTimeout = 4000;
                socket.SendTimeout = 4000;
                var stream = socket.GetStream();
                byte[] peek = new byte[1];
                socket.Client.Receive(peek, SocketFlags.Peek);
                if (peek[0] == 22) {
                    Interlocked.Increment(ref handshakes);
                    using (var tls = new SslStream(stream)) {
                        tls.AuthenticateAsServer(certificate);
                        Write(tls, "HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n");
                    }
                    return;
                }
                string request = Line(stream);
                var fields = new WebHeaderCollection();
                for (string line; (line = Line(stream)) != "";) fields.Add(line);
                if (request.StartsWith("GET /socket ") && fields["X-Probe"] == "ok" &&
                    fields["Sec-WebSocket-Key"] != null) {
                    Echo(stream, fields["Sec-WebSocket-Key"]).GetAwaiter().GetResult();
                    return;
                }
                var body = Read(stream, int.Parse(fields["Content-Length"] ?? "0"));
                string status = "200 OK";
                string extra = "";
                if (request.StartsWith("POST /echo?test=1 ") && fields["X-Probe"] == "ok") {
                    status = "201 Created";
                    extra = "X-Result: received\r\n";
                } else if (request.StartsWith("GET /redirect ")) {
                    status = "302 Found";
                    extra = "Location: /echo\r\n";
                } else if (request.StartsWith("GET /wait ")) {
                    Thread.Sleep(900);
                } else if (request.StartsWith("GET /chunks ")) {
                    Write(stream, "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n"
                        + "3\r\nabc\r\n3\r\ndef\r\n0\r\n\r\n");
                    return;
                } else {
                    status = "404 Not Found";
                }
                Write(stream, "HTTP/1.1 " + status + "\r\n" + extra +
                      "Connection: close\r\nContent-Length: " + body.Length + "\r\n\r\n");
                stream.Write(body, 0, body.Length);
            } catch (IOException) { }
              catch (SocketException) { }
              catch (WebSocketException) { }
              catch (OperationCanceledException) { }
              catch (System.Security.Authentication.AuthenticationException) { }
        }
    }

    public void Dispose() {
        listener.Stop();
        certificate.Dispose();
    }
}
