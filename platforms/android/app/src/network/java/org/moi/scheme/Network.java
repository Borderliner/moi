package org.moi.scheme;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.Proxy;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeUnit;
import okhttp3.Headers;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;
import okhttp3.WebSocket;
import okio.ByteString;

// Referenced by platforms/android/native/network.c, only packaged for a network import.
public final class Network {
    private static final OkHttpClient BASE = new OkHttpClient.Builder()
            .followRedirects(false).followSslRedirects(false).retryOnConnectionFailure(false).build();
    private WebSocket socket;
    private SocketInbox inbox;
    private int timeout;
    private int status = -1;
    private byte[] data;
    private byte[] headers;
    private String error;

    private static byte[] encode(Headers fields) {
        StringBuilder text = new StringBuilder();
        for (int i = 0; i < fields.size(); i++) {
            text.append(fields.name(i)).append(": ").append(fields.value(i)).append('\n');
        }
        return text.toString().getBytes(StandardCharsets.UTF_8);
    }

    private static byte[] read(InputStream input, int limit) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] chunk = new byte[16384];
        for (int count; (count = input.read(chunk)) != -1; ) {
            if (count > limit - out.size()) throw new IOException("response too large");
            out.write(chunk, 0, count);
        }
        return out.toByteArray();
    }

    public Network(String method, String url, String fields, byte[] input, int timeout, int limit) {
        try {
            OkHttpClient.Builder builder = BASE.newBuilder()
                    .callTimeout(timeout, TimeUnit.MILLISECONDS)
                    .connectTimeout(timeout, TimeUnit.MILLISECONDS)
                    .readTimeout(timeout, TimeUnit.MILLISECONDS)
                    .writeTimeout(timeout, TimeUnit.MILLISECONDS);
            if (url.startsWith("http://")) builder.proxy(Proxy.NO_PROXY);
            OkHttpClient client = builder.build();
            Request.Builder request = new Request.Builder().url(url).header("Accept-Encoding", "identity");
            for (String line : fields.split("\r\n")) {
                if (line.isEmpty()) continue;
                int colon = line.indexOf(':');
                request.addHeader(line.substring(0, colon), line.substring(colon + 2));
            }
            if (method.equals("WEBSOCKET")) {
                this.timeout = timeout;
                inbox = new SocketInbox(limit);
                socket = client.newWebSocket(request.build(), inbox);
                receive();
                if (status != 101) {
                    socket.cancel();
                    status = -1;
                }
                return;
            }
            boolean body = input.length > 0 || method.equals("POST") || method.equals("PUT") || method.equals("PATCH");
            request.method(method, body ? RequestBody.create(input, null) : null);
            try (Response response = client.newCall(request.build()).execute()) {
                headers = encode(response.headers());
                data = read(response.body().byteStream(), limit);
                status = response.code();
            }
        } catch (IOException | RuntimeException e) {
            // Do not copy URLs or credentials into public error messages.
            error = e.getClass().getSimpleName();
        }
    }
    public boolean send(byte[] input, boolean text) {
        return text ? socket.send(new String(input, StandardCharsets.UTF_8)) : socket.send(ByteString.of(input));
    }

    public void receive() {
        try {
            SocketInbox.Message item = inbox.take(timeout);
            status = item.type;
            data = item.bytes;
        } catch (IOException e) {
            error = e.getClass().getSimpleName();
            status = -1;
            socket.cancel();
        }
    }

    public void close() {
        socket.close(1000, null);
    }
}
