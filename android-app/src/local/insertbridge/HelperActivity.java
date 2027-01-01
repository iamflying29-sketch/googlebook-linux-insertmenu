package local.insertbridge;

import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.os.Bundle;
import android.os.Handler;
import android.text.Editable;
import android.text.TextWatcher;
import android.util.Log;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.EditText;
import android.widget.FrameLayout;

/**
 * Invisible focus holder. While focused, the injected insert key reaches
 * Gboard, so the real insert menu opens targeted at the hidden input field.
 * Committed text goes to the clipboard and is signalled for paste-back.
 * A watchdog closes the activity if nothing is picked.
 */
public class HelperActivity extends Activity {
    private static final String TAG = "InsertBridge";
    private EditText sink;
    private volatile boolean committed = false;
    private boolean readySignalled = false;
    private final Handler h = new Handler();

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        WindowManager.LayoutParams lp = getWindow().getAttributes();
        lp.width = 2;
        lp.height = 2;
        lp.gravity = Gravity.TOP | Gravity.START;
        lp.x = 0; lp.y = 0;
        getWindow().setAttributes(lp);
        getWindow().setBackgroundDrawableResource(android.R.color.transparent);

        sink = new EditText(this);
        sink.setTextSize(1);
        FrameLayout fl = new FrameLayout(this);
        fl.addView(sink, 2, 2);
        setContentView(fl);

        sink.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c) {}
            public void onTextChanged(CharSequence s, int a, int b, int c) {}
            public void afterTextChanged(Editable s) {
                if (committed || s.length() == 0) return;
                committed = true;
                String text = s.toString();
                Log.i(TAG, "INSERTBRIDGE-COMMITTED len=" + text.length());
                try {
                    java.io.File dir = getExternalFilesDir(null);
                    java.io.File f = new java.io.File(dir, "pending.txt");
                    java.io.FileOutputStream fos = new java.io.FileOutputStream(f);
                    fos.write(text.getBytes("UTF-8"));
                    fos.close();
                    Log.i(TAG, "INSERTBRIDGE-WRITTEN " + f.getAbsolutePath());
                } catch (Throwable t) {
                    Log.e(TAG, "pending write failed", t);
                }
                try {
                    ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                    cm.setPrimaryClip(ClipData.newPlainText("insert", text));
                } catch (Throwable t) {
                    Log.e(TAG, "clipboard write failed", t);
                }
                h.postDelayed(() -> finish(), 200);
            }
        });

        // watchdog: if nothing was picked, go away quietly
        h.postDelayed(() -> {
            if (!committed) {
                Log.i(TAG, "INSERTBRIDGE-TIMEOUT");
                finish();
            }
        }, 15000);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            InsertBridgeService.setHelperAlive(true);
            sink.requestFocus();
            if (!readySignalled) {
                readySignalled = true;
                Log.i(TAG, "INSERTBRIDGE-HELPER-READY");
            }
        }
    }

    @Override
    protected void onDestroy() {
        InsertBridgeService.setHelperAlive(false);
        super.onDestroy();
        Log.i(TAG, "INSERTBRIDGE-HELPER-GONE committed=" + committed);
    }
}
