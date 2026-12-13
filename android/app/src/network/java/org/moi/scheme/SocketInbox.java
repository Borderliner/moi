package org.moi.scheme;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayDeque;
import java.util.concurrent.TimeUnit;
import okhttp3.Response;
import okhttp3.WebSocket;
import okhttp3.WebSocketListener;
import okio.ByteString;

// OkHttp delivers complete messages on its own threads. Only the owning
// Chez worker reads from the queue, in arrival order, with bounded waits.
final class SocketInbox extends WebSocketListener {
    static final class Message {
        final int type;
        final byte[] bytes;
        Message(int type, byte[] bytes) { this.type = type; this.bytes = bytes; }
    }

    private final int limit;
    private final ArrayDeque<Message> queue = new ArrayDeque<>();
    private int queued;
    private boolean closed;
    private IOException failure;

    SocketInbox(int limit) { this.limit = limit; }

    private synchronized void put(WebSocket socket, Message message) {
        if (closed) return;
        if (queue.size() >= 32 || message.bytes.length > limit - queued) {
            failure = new IOException("WebSocket inbox full");
            closed = true;
            socket.cancel();
        } else {
            queue.addLast(message);
            queued += message.bytes.length;
        }
        notifyAll();
    }

    synchronized Message take(int timeout) throws IOException {
        long end = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(timeout);
        while (queue.isEmpty() && !closed) {
            long remaining = end - System.nanoTime();
            if (remaining <= 0) throw new java.net.SocketTimeoutException();
            try {
                TimeUnit.NANOSECONDS.timedWait(this, remaining);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new IOException(e);
            }
        }
        Message item = queue.pollFirst();
        if (item != null) {
            queued -= item.bytes.length;
            return item;
        }
        if (failure != null) throw failure;
        return new Message(0, new byte[0]);
    }

    @Override public void onOpen(WebSocket socket, Response response) {
        put(socket, new Message(101, new byte[0]));
    }

    @Override public void onMessage(WebSocket socket, String text) {
        put(socket, new Message(1, text.getBytes(StandardCharsets.UTF_8)));
    }

    @Override public void onMessage(WebSocket socket, ByteString binary) {
        put(socket, new Message(2, binary.toByteArray()));
    }

    @Override public synchronized void onClosing(WebSocket socket, int code, String reason) {
        closed = true;
        notifyAll();
        socket.close(1000, null);
    }

    @Override public synchronized void onFailure(WebSocket socket, Throwable cause, Response response) {
        if (!closed) failure = new IOException(cause);
        closed = true;
        notifyAll();
    }
}
