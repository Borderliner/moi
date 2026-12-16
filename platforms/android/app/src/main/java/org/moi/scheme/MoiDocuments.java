package org.moi.scheme;

import android.app.Activity;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.Intent;
import android.content.UriPermission;
import android.database.Cursor;
import android.net.Uri;
import android.os.Environment;
import android.provider.DocumentsContract;
import android.provider.OpenableColumns;
import android.webkit.MimeTypeMap;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashSet;
import java.util.Locale;
import java.util.Set;

// A dialog result owns no open streams. Only the picker and its result run
// on the main looper. All provider reads may run on Chez worker threads.
final class MoiDocuments {
    private static final int FIRST = 0x4d60, OPEN = 1, MANY = 2, SAVE = 3, FOLDER = 4;
    private static final int LIMIT = 4 * 1024 * 1024;
    private static final byte[] YES = {'Y'}, CANCEL = {'C'}, DENIED = {'P'}, ERROR = {'E'};
    private final Activity owner;
    private boolean pending;
    private byte[] result;

    MoiDocuments(Activity owner) { this.owner = owner; }

    private static byte[] utf8(String s) {
        return s == null ? null : s.getBytes(StandardCharsets.UTF_8);
    }

    private synchronized void finish(byte[] reply) {
        result = reply;
        pending = false;
    }

    private synchronized byte[] take() {
        byte[] reply = result;
        result = null;
        return reply;
    }

    private synchronized byte[] start(int kind, String value) {
        if (pending || result != null) return null;
        pending = true;
        owner.runOnUiThread(() -> {
            try {
                if (owner.isFinishing() || owner.isDestroyed()) { finish(CANCEL); return; }
                Intent intent = new Intent(kind == FOLDER ? Intent.ACTION_OPEN_DOCUMENT_TREE :
                        kind == SAVE ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT);
                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
                if (kind == SAVE) intent.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                if (kind != FOLDER) {
                    intent.addCategory(Intent.CATEGORY_OPENABLE);
                    if (kind == SAVE) intent.putExtra(Intent.EXTRA_TITLE, value);
                    if (kind == MANY) intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
                    String filter = kind == SAVE ? value.substring(value.lastIndexOf('.') + 1) : value;
                    Set<String> types = new LinkedHashSet<>();
                    for (String extension : filter.split(";")) {
                        String type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension.toLowerCase(Locale.ROOT));
                        // Unrecognized extensions must remain selectable.
                        if (type == null) { types.clear(); break; }
                        types.add(type);
                    }
                    intent.setType(types.size() == 1 ? types.iterator().next() :
                                   kind == SAVE ? "application/octet-stream" : "*/*");
                    if (types.size() > 1) intent.putExtra(Intent.EXTRA_MIME_TYPES, types.toArray(new String[0]));
                }
                owner.startActivityForResult(intent, FIRST + kind);
            } catch (SecurityException denied) { finish(DENIED); }
              catch (RuntimeException unavailable) { finish(ERROR); }
        });
        return YES;
    }

    private static void append(ByteArrayOutputStream out, Uri uri, boolean folder) throws IOException {
        if (uri == null || !"content".equals(uri.getScheme())) throw new IOException("Invalid document");
        byte[] bytes = utf8(uri.toString());
        if (bytes.length + 2 > LIMIT - out.size()) throw new IOException("Listing too large");
        out.write(folder ? 'D' : 'F');
        out.write(bytes);
        out.write(0);
    }

    boolean receive(int request, int code, Intent data) {
        int kind = request - FIRST;
        if (kind < OPEN || kind > FOLDER) return false;
        if (code != Activity.RESULT_OK || data == null) { finish(CANCEL); return true; }
        try {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            ClipData items = data.getClipData();
            if (kind == MANY && items != null && items.getItemCount() > 0) {
                for (int i = 0; i < items.getItemCount(); ++i) append(out, items.getItemAt(i).getUri(), false);
            } else append(out, data.getData(), kind == FOLDER);
            finish(out.toByteArray());
        } catch (SecurityException denied) { finish(DENIED); }
          catch (IOException | RuntimeException invalid) { finish(ERROR); }
        return true;
    }

    private byte[] directory(int index) {
        if (index == 0) return utf8(owner.getFilesDir().getAbsolutePath());
        String type;
        switch (index) {
            case 2: type = Environment.DIRECTORY_DOCUMENTS; break;
            case 3: type = Environment.DIRECTORY_DOWNLOADS; break;
            case 4: type = Environment.DIRECTORY_MUSIC; break;
            case 5: type = Environment.DIRECTORY_PICTURES; break;
            case 6: type = Environment.DIRECTORY_MOVIES; break;
            default: return null;
        }
        File dir = owner.getExternalFilesDir(type);
        return dir == null ? null : utf8(dir.getAbsolutePath());
    }

    private static byte[] children(ContentResolver resolver, Uri tree) throws IOException {
        String id = tree.getPathSegments().size() == 2 ? DocumentsContract.getTreeDocumentId(tree)
                : DocumentsContract.getDocumentId(tree);
        Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id);
        String[] columns = {DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_MIME_TYPE};
        try (Cursor cursor = resolver.query(children, columns, null, null, null)) {
            if (cursor == null) return null;
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            while (cursor.moveToNext()) {
                append(out, DocumentsContract.buildDocumentUriUsingTree(tree, cursor.getString(0)),
                       DocumentsContract.Document.MIME_TYPE_DIR.equals(cursor.getString(1)));
            }
            return out.toByteArray();
        }
    }

    byte[] request(int op, byte[] input, byte[] bytes, int arg) {
        try {
            String value = new String(input, StandardCharsets.UTF_8);
            if (op >= OPEN && op <= FOLDER) return start(op, value);
            if (op == 5) return take();
            if (op == 13) return directory(arg);
            ContentResolver resolver = owner.getContentResolver();
            Uri uri = Uri.parse(value);
            if (!"content".equals(uri.getScheme())) return null;
            switch (op) {
                case 6:
                    if (uri.getPathSegments().size() == 2 && "tree".equals(uri.getPathSegments().get(0)))
                        uri = DocumentsContract.buildDocumentUriUsingTree(uri, DocumentsContract.getTreeDocumentId(uri));
                    try (Cursor row = resolver.query(uri, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null)) {
                        return row != null && row.moveToFirst() ? utf8(row.getString(0)) : null;
                    }
                case 7:
                    try (InputStream stream = resolver.openInputStream(uri)) {
                        if (stream == null) return null;
                        ByteArrayOutputStream out = new ByteArrayOutputStream();
                        byte[] block = new byte[16384];
                        int n;
                        while ((n = stream.read(block)) != -1) {
                            if (n <= 0 || n > arg - out.size()) return null;
                            out.write(block, 0, n);
                        }
                        return out.toByteArray();
                    }
                case 8:
                    try (OutputStream stream = resolver.openOutputStream(uri, "wt")) {
                        if (stream == null) return null;
                        stream.write(bytes);
                    }
                    return YES;
                case 9:
                    resolver.takePersistableUriPermission(uri, arg);
                    return YES;
                case 10:
                    for (UriPermission grant : resolver.getPersistedUriPermissions()) {
                        if (uri.equals(grant.getUri()) && ((arg & 1) == 0 || grant.isReadPermission())
                                && ((arg & 2) == 0 || grant.isWritePermission())) return YES;
                    }
                    return null;
                case 11:
                    resolver.releasePersistableUriPermission(uri, arg);
                    return YES;
                case 12: return children(resolver, uri);
                default: return null;
            }
        } catch (IOException | RuntimeException unavailable) { return null; }
    }
}
