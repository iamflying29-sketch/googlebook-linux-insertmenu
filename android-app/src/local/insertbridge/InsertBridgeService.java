package local.insertbridge;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.AccessibilityServiceInfo;
import android.content.Intent;
import android.os.Handler;
import android.os.HandlerThread;
import android.util.Log;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityWindowInfo;

import java.util.List;

/**
 * Watches for the contextual insert key while a Linux (linuxhub bridge) window
 * is focused. The consume-or-pass decision is instant, all real work runs on a
 * background thread so the input pipeline never stalls.
 */
public class InsertBridgeService extends AccessibilityService {
    private static final String TAG = "InsertBridge";
    private static final int KEYCODE_CONTEXTUAL_INSERT = 340;
    private static final String BRIDGE_PKG_PREFIX = "com.google.android.linuxhub.bridge";

    private volatile boolean linuxFocused = false;
    private volatile long lastLaunchMs = 0;
    private Handler worker;

    @Override
    public void onServiceConnected() {
        Log.i(TAG, "service connected");
        HandlerThread t = new HandlerThread("ib-worker");
        t.start();
        worker = new Handler(t.getLooper());
        AccessibilityServiceInfo info = getServiceInfo();
        if (info != null) {
            info.flags |= AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS;
            info.flags |= AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS;
            setServiceInfo(info);
        }
        worker.post(this::refreshFocusNow);
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        if (event == null) return;
        int type = event.getEventType();
        if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
                || type == AccessibilityEvent.TYPE_WINDOWS_CHANGED) {
            CharSequence pkg = event.getPackageName();
            if (pkg != null) {
                String p = pkg.toString();
                // Only real application windows count as focus evidence. The IME,
                // our own helper, and system transient windows fire constantly and
                // would poison the tracking.
                if (p.equals(getPackageName())) return;
                if (p.startsWith("com.google.android.inputmethod")) return;
                if (p.equals("com.android.systemui") || p.equals("android")) return;
                if (p.startsWith(BRIDGE_PKG_PREFIX)) {
                    linuxFocused = true;
                } else {
                    linuxFocused = false;
                }
            }
        }
    }

    @Override
    protected boolean onKeyEvent(KeyEvent event) {
        if (event.getAction() != KeyEvent.ACTION_DOWN) return false;
        if (event.getKeyCode() != KEYCODE_CONTEXTUAL_INSERT) return false;
        if (!linuxFocused) {
            Log.i(TAG, "insert key seen but linuxFocused=false, passing through");
            return false;
        }
        long now = System.currentTimeMillis();
        if (helperAliveStatic || now - lastLaunchMs < 8000) {
            Log.i(TAG, "insert key ignored: cycle active alive=" + helperAliveStatic);
            return true; // consume silently rather than stack cycles
        }
        Log.i(TAG, "insert key consumed in linux context");
        worker.post(() -> {
            try {
                refreshFocusNow();
                if (!linuxFocused) {
                    Log.i(TAG, "recheck says not linux, aborting");
                    return;
                }
                Intent i = new Intent(this, HelperActivity.class);
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                        | Intent.FLAG_ACTIVITY_NO_ANIMATION
                        | Intent.FLAG_ACTIVITY_NO_HISTORY);
                lastLaunchMs = System.currentTimeMillis();
                startActivity(i);
                Log.i(TAG, "helper launched");
            } catch (Throwable t) {
                Log.e(TAG, "helper launch failed", t);
            }
        });
        return true;
    }

    private void refreshFocusNow() {
        try {
            List<AccessibilityWindowInfo> wins = getWindows();
            if (wins == null) return;
            boolean sawBridge = false;
            boolean sawOther = false;
            for (AccessibilityWindowInfo w : wins) {
                if (!w.isFocused() && !w.isActive()) continue;
                android.view.accessibility.AccessibilityNodeInfo root = w.getRoot();
                if (root == null) continue;
                CharSequence pkg = root.getPackageName();
                if (pkg == null) continue;
                String p = pkg.toString();
                if (p.startsWith(BRIDGE_PKG_PREFIX)) sawBridge = true;
                else if (!p.equals(getPackageName())) sawOther = true;
            }
            if (sawBridge) linuxFocused = true;
            else if (sawOther) linuxFocused = false;
        } catch (Throwable t) {
            Log.w(TAG, "focus refresh failed", t);
        }
    }

    public static void setHelperAlive(boolean alive) {
        helperAliveStatic = alive;
    }
    private static volatile boolean helperAliveStatic = false;

    @Override
    public void onInterrupt() {}
}
