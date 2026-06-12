package com.codex.firetvhome;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.AccessibilityServiceInfo;
import android.content.ComponentName;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityEvent;

public class HomeRedirectService extends AccessibilityService {
    private static final String AMAZON_LAUNCHER_PACKAGE = "com.amazon.tv.launcher";
    private static final String AMAZON_HOME_STARTER_PACKAGE = "com.amazon.firehomestarter";
    private static final String AMAZON_HOME_ACTIVITY = "com.amazon.tv.launcher.ui.HomeActivity_vNext";
    private static final ComponentName PROJECTIVY_HOME =
            new ComponentName("com.spocky.projengmenu", "com.spocky.projengmenu.ui.home.MainActivity");
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable redirectRunnable = new RedirectRunnable(this);
    private long lastLaunchAt;

    @Override
    protected void onServiceConnected() {
        AccessibilityServiceInfo info = getServiceInfo();
        if (info != null) {
            info.flags |= AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS;
            setServiceInfo(info);
        }
        try {
            extractAndCopyWallpaper();
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    private void extractAndCopyWallpaper() {
        java.io.File destDir = new java.io.File("/sdcard/Projectivy");
        if (!destDir.exists()) {
            destDir.mkdirs();
        }
        java.io.File destFile = new java.io.File(destDir, "apple_tv_wallpaper.jpg");
        if (destFile.exists() && destFile.length() > 0) {
            return; // Already extracted
        }

        java.io.InputStream in = null;
        java.io.OutputStream out = null;
        try {
            in = getResources().openRawResource(R.raw.apple_tv_wallpaper);
            out = new java.io.FileOutputStream(destFile);
            byte[] buffer = new byte[8192];
            int read;
            while ((read = in.read(buffer)) != -1) {
                out.write(buffer, 0, read);
            }
        } catch (java.io.IOException e) {
            e.printStackTrace();
        } finally {
            if (in != null) {
                try { in.close(); } catch (java.io.IOException e) {}
            }
            if (out != null) {
                try { out.close(); } catch (java.io.IOException e) {}
            }
        }
    }

    @Override
    protected boolean onKeyEvent(KeyEvent event) {
        if (event.getKeyCode() != KeyEvent.KEYCODE_HOME) {
            return super.onKeyEvent(event);
        }

        if (event.getAction() == KeyEvent.ACTION_DOWN) {
            scheduleProjectivyLaunches();
        }
        return true;
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        if (event == null) {
            return;
        }

        CharSequence packageName = event.getPackageName();
        if (packageName == null) {
            return;
        }

        String foregroundPackage = packageName.toString();
        CharSequence className = event.getClassName();
        String foregroundClass = className == null ? "" : className.toString();

        if ((AMAZON_LAUNCHER_PACKAGE.equals(foregroundPackage)
                && AMAZON_HOME_ACTIVITY.equals(foregroundClass))
                || AMAZON_HOME_STARTER_PACKAGE.equals(foregroundPackage)) {
            scheduleProjectivyLaunches();
        }
    }

    @Override
    public void onInterrupt() {
    }

    private void launchProjectivy() {
        long now = System.currentTimeMillis();
        if (now - lastLaunchAt <= 600) {
            return;
        }
        lastLaunchAt = now;

        Intent intent = new Intent(Intent.ACTION_MAIN);
        intent.addCategory(Intent.CATEGORY_HOME);
        intent.setComponent(PROJECTIVY_HOME);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                | Intent.FLAG_ACTIVITY_CLEAR_TOP
                | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        startActivity(intent);
    }

    private void scheduleProjectivyLaunches() {
        launchProjectivy();
        handler.postDelayed(redirectRunnable, 300);
        handler.postDelayed(redirectRunnable, 900);
    }

    private static final class RedirectRunnable implements Runnable {
        private final HomeRedirectService service;

        RedirectRunnable(HomeRedirectService service) {
            this.service = service;
        }

        @Override
        public void run() {
            service.launchProjectivy();
        }
    }
}
