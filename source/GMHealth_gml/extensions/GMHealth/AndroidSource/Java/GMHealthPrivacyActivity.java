package ${YYAndroidPackageName};

import android.app.Activity;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/** What the player sees after tapping "privacy policy" on Health Connect's permission screen: the game's text from the
 *  options of the GMHealth extension and a button to its privacy policy. Health Connect shows no permission screen for an
 *  app that has no such page. */
public class GMHealthPrivacyActivity extends Activity {
    private String read(String name) {
        try {
            ApplicationInfo i = getPackageManager().getApplicationInfo(getPackageName(), PackageManager.GET_META_DATA);
            Object v = (i.metaData == null) ? null : i.metaData.get(name);
            return (v == null) ? "" : v.toString();
        } catch (Exception e) { return ""; }
    }

    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        setTitle(getApplicationInfo().loadLabel(getPackageManager()));
        int pad = (int) (24 * getResources().getDisplayMetrics().density);
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setPadding(pad, pad * 2, pad, pad);
        TextView title = new TextView(this);
        title.setText(getTitle());
        title.setTextSize(24);
        box.addView(title);
        TextView text = new TextView(this);
        text.setText(read("gmhealth.privacy_text"));
        text.setTextSize(17);
        text.setPadding(0, pad / 2, 0, pad);
        box.addView(text);
        final String url = read("gmhealth.privacy_url");
        if (url.startsWith("https://")) {
            Button b = new Button(this);
            b.setText(url);
            b.setAllCaps(false);
            b.setOnClickListener(v -> {
                try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url))); } catch (Exception e) { }
            });
            box.addView(b);
        }
        Button close = new Button(this);
        close.setText(android.R.string.ok);
        close.setOnClickListener(v -> finish());
        box.addView(close);
        ScrollView scroll = new ScrollView(this);
        scroll.addView(box);
        setContentView(scroll);
    }
}
