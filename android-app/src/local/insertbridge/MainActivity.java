package local.insertbridge;

import android.app.Activity;
import android.os.Bundle;
import android.widget.TextView;
import android.view.ViewGroup;
import android.graphics.Color;

public class MainActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        TextView tv = new TextView(this);
        tv.setText("Insert Bridge\n\nEnable the Insert Bridge accessibility service in Settings, then press the insert key in a Linux app.");
        tv.setTextSize(18);
        tv.setTextColor(Color.WHITE);
        tv.setBackgroundColor(Color.rgb(24, 24, 28));
        tv.setPadding(48, 48, 48, 48);
        tv.setLayoutParams(new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(tv);
    }
}
