package com.vortx.inappbrowser;

import android.app.Activity;
import android.graphics.Color;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.TextView;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * In-app browser with a hard gate.
 *
 * A full screen WebView is pushed over the Godot view. While it is up the
 * plugin swallows the back button, draws no toolbar and shows no exit control,
 * so there is no way out of the page except waiting out the lock. When the
 * timer expires the exit button appears and closing returns to the game.
 */
public class InAppBrowser extends GodotPlugin {

	private FrameLayout root;
	private FrameLayout layer;
	private WebView web;
	private TextView countdown;
	private Button exit;
	private final Handler ui = new Handler(Looper.getMainLooper());
	private int secondsLeft = 0;
	private boolean open = false;

	private final Runnable tick = new Runnable() {
		@Override
		public void run() {
			if (!open) {
				return;
			}
			secondsLeft--;
			if (secondsLeft > 0) {
				if (countdown != null) {
					countdown.setText(String.valueOf(secondsLeft));
				}
				ui.postDelayed(this, 1000L);
			} else {
				unlock();
			}
		}
	};

	public InAppBrowser(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "InAppBrowser";
	}

	@Override
	public List<String> getPluginMethods() {
		return Arrays.asList("open", "close", "isOpen");
	}

	@Override
	public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> out = new HashSet<>();
		out.add(new SignalInfo("browser_closed"));
		return out;
	}

	@UsedByGodot
	public void open(final String url, final int lockSeconds) {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(new Runnable() {
			@Override
			public void run() {
				if (open) {
					return;
				}
				root = a.findViewById(android.R.id.content);
				if (root == null) {
					return;
				}

				layer = new FrameLayout(a);
				layer.setBackgroundColor(Color.BLACK);
				layer.setClickable(true);

				web = new WebView(a);
				WebSettings ws = web.getSettings();
				ws.setJavaScriptEnabled(true);
				ws.setDomStorageEnabled(true);
				ws.setMediaPlaybackRequiresUserGesture(false);
				ws.setSupportMultipleWindows(false);
				web.setWebViewClient(new WebViewClient());
				layer.addView(web, new FrameLayout.LayoutParams(
						ViewGroup.LayoutParams.MATCH_PARENT,
						ViewGroup.LayoutParams.MATCH_PARENT));

				// a small countdown so the lock is visible rather than mysterious
				countdown = new TextView(a);
				countdown.setTextColor(Color.WHITE);
				countdown.setTextSize(14f);
				countdown.setPadding(28, 18, 28, 18);
				countdown.setBackgroundColor(0x99000000);
				countdown.setText(String.valueOf(lockSeconds));
				FrameLayout.LayoutParams clp = new FrameLayout.LayoutParams(
						ViewGroup.LayoutParams.WRAP_CONTENT,
						ViewGroup.LayoutParams.WRAP_CONTENT,
						Gravity.TOP | Gravity.CENTER_HORIZONTAL);
				clp.topMargin = 40;
				layer.addView(countdown, clp);

				// the only exit, hidden until the lock runs out
				exit = new Button(a);
				exit.setText("Back to the game");
				exit.setVisibility(View.GONE);
				exit.setOnClickListener(new View.OnClickListener() {
					@Override
					public void onClick(View v) {
						close();
					}
				});
				FrameLayout.LayoutParams elp = new FrameLayout.LayoutParams(
						ViewGroup.LayoutParams.WRAP_CONTENT,
						ViewGroup.LayoutParams.WRAP_CONTENT,
						Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
				elp.bottomMargin = 60;
				layer.addView(exit, elp);

				root.addView(layer, new FrameLayout.LayoutParams(
						ViewGroup.LayoutParams.MATCH_PARENT,
						ViewGroup.LayoutParams.MATCH_PARENT));

				open = true;
				secondsLeft = Math.max(1, lockSeconds);
				web.loadUrl(url);
				ui.postDelayed(tick, 1000L);
			}
		});
	}

	private void unlock() {
		if (countdown != null) {
			countdown.setVisibility(View.GONE);
		}
		if (exit != null) {
			exit.setVisibility(View.VISIBLE);
		}
	}

	@UsedByGodot
	public boolean isOpen() {
		return open;
	}

	@UsedByGodot
	public void close() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(new Runnable() {
			@Override
			public void run() {
				if (!open) {
					return;
				}
				open = false;
				ui.removeCallbacks(tick);
				if (layer != null && root != null) {
					root.removeView(layer);
				}
				if (web != null) {
					web.stopLoading();
					web.destroy();
				}
				layer = null;
				web = null;
				countdown = null;
				exit = null;
				emitSignal("browser_closed");
			}
		});
	}

	@Override
	public boolean onMainBackPressed() {
		// while the browser is up, back is swallowed: waiting out the lock is the
		// only way out, which is exactly what the gate is for
		return open;
	}

	@Override
	public void onMainPause() {
		if (web != null) {
			web.onPause();
		}
	}

	@Override
	public void onMainResume() {
		if (web != null) {
			web.onResume();
		}
	}
}
