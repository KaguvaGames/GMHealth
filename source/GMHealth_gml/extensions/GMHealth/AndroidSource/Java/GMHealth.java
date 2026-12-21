package ${YYAndroidPackageName};

import android.content.Intent;

/** The class GameMaker makes. The work is in GMHealthKotlin; here the answers of the permission screens come in. */
public class GMHealth extends GMHealthInternal {
    static final int REQUEST_CODE = 27461;
    private static Runnable waiting = null;

    /** The next permission screen's end runs this once */
    static synchronized void expect(Runnable then) { waiting = then; }

    private static void finished() {
        Runnable then;
        synchronized (GMHealth.class) { then = waiting; waiting = null; }
        if (then != null) then.run();
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] results) {
        if (requestCode == REQUEST_CODE) finished();
    }

    @Override
    public void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == REQUEST_CODE) finished();
    }
}
