package com.vortx.cloud;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.util.Log;

import androidx.credentials.Credential;
import androidx.credentials.CredentialManager;
import androidx.credentials.CredentialManagerCallback;
import androidx.credentials.GetCredentialRequest;
import androidx.credentials.GetCredentialResponse;
import androidx.credentials.exceptions.GetCredentialException;

import com.google.android.gms.auth.api.signin.GoogleSignIn;
import com.google.android.gms.auth.api.signin.GoogleSignInAccount;
import com.google.android.gms.auth.api.signin.GoogleSignInClient;
import com.google.android.gms.auth.api.signin.GoogleSignInOptions;
import com.google.android.gms.common.api.ApiException;
import com.google.android.libraries.identity.googleid.GetGoogleIdOption;
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential;
import com.google.android.gms.tasks.OnCompleteListener;
import com.google.android.gms.tasks.Task;
import com.google.firebase.auth.AuthCredential;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseUser;
import com.google.firebase.auth.GoogleAuthProvider;
import com.google.firebase.firestore.DocumentReference;
import com.google.firebase.firestore.DocumentSnapshot;
import com.google.firebase.firestore.WriteBatch;
import com.google.firebase.firestore.FieldValue;
import com.google.firebase.firestore.FirebaseFirestore;
import com.google.firebase.firestore.Query;
import com.google.firebase.firestore.QueryDocumentSnapshot;
import com.google.firebase.firestore.QuerySnapshot;
import com.google.firebase.Timestamp;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Cloud identity for VORTX.
 *
 * Google sign-in runs through the Play services sign-in client, the returned ID
 * token is exchanged for a Firebase credential, and from then on the player's
 * own document in the Firestore collection "game" is keyed by their Firebase
 * uid. Nothing is written under any other key: the security rules allow a
 * player to touch their own document and nothing else.
 */
public class VortxCloud extends GodotPlugin {

	private static final String TAG = "VortxCloud";
	private static final int RC_SIGN_IN = 9061;
	private static final String COLLECTION = "game";

	// client_type 3 in google-services.json: the web client, which is the
	// audience the Android sign-in must ask for an ID token against
	private static final String WEB_CLIENT_ID =
			"978425464858-r9049sd8n9habb28lv82k5js0rcosusa.apps.googleusercontent.com";

	private GoogleSignInClient signInClient;

	public VortxCloud(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "VortxCloud";
	}

	@Override
	public List<String> getPluginMethods() {
		return Arrays.asList("signIn", "signOut", "currentUid", "currentEmail", "writeSelf", "readSelf",
				"loadBalance", "credit", "spend", "loadConfig", "loadBoard", "writeBoardEntry",
				"requestWithdrawal", "cancelWithdrawal", "loadWithdrawals",
				"writeCode", "attachInvite", "loadReferrals", "loadMyInvite", "initialInvite", "checkSignature",
				"loadProgress", "writeProgress");
	}

	@Override
	public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> out = new HashSet<>();
		out.add(new SignalInfo("signed_in", String.class, String.class));
		out.add(new SignalInfo("sign_in_failed", String.class));
		out.add(new SignalInfo("self_written", String.class));
		out.add(new SignalInfo("self_read", String.class));
		out.add(new SignalInfo("cloud_error", String.class));
		out.add(new SignalInfo("balance_loaded", int.class, float.class, int.class, String.class));
		out.add(new SignalInfo("credit_done", String.class, int.class, float.class));
		out.add(new SignalInfo("config_loaded", String.class));
		out.add(new SignalInfo("board_loaded", String.class, String.class));
		out.add(new SignalInfo("board_written", String.class));
		out.add(new SignalInfo("withdrawal_sent", String.class));
		out.add(new SignalInfo("withdrawal_cancelled", String.class));
		// the player's own claim history, as a JSON array. Read-only: this is the
		// same record the console pays from, shown back to him
		out.add(new SignalInfo("withdrawals_loaded", String.class));
		// referrals: the code is published by its owner, an invite is attached
		// once by the invited player, and the list comes back to the inviter
		out.add(new SignalInfo("code_written", String.class));
		out.add(new SignalInfo("invite_attached", String.class));
		out.add(new SignalInfo("referrals_loaded", String.class));
		// "is there already a referral for me?" - the answer that stops the retry
		out.add(new SignalInfo("my_invite_loaded", String.class));
		out.add(new SignalInfo("hold_loaded", String.class, double.class));
		// the account's own creation time, from the database's metadata. Not the
		// phone's clock and not a field the player can write.
		out.add(new SignalInfo("account_created", String.class));
		out.add(new SignalInfo("signature_checked", String.class));
		out.add(new SignalInfo("progress_loaded", String.class));
		out.add(new SignalInfo("progress_written", String.class));
		return out;
	}

	// ---------------------------------------------------------------- sign in

	// Sign-in. Credential Manager first, because it is the only route that can
	// put the player back in his own account with no tap after a reinstall: the
	// Google account on the phone remembers the app, Firebase's own state does
	// not survive an uninstall. The old intent-based flow stays underneath as a
	// fallback for a device where Credential Manager is not available.
	@UsedByGodot
	public void signIn() {
		final Activity a = getActivity();
		if (a == null) {
			emit("sign_in_failed", "no activity");
			return;
		}
		FirebaseUser existing = FirebaseAuth.getInstance().getCurrentUser();
		if (existing != null) {
			emitSignedIn(existing);
			return;
		}
		signInWithCredentialManager(a, true);
	}

	// tryAutoSelect true asks for a silent restore; false is the version that
	// lets the player pick an account when the silent one finds nothing
	private void signInWithCredentialManager(final Activity a, final boolean tryAutoSelect) {
		try {
			CredentialManager cm = CredentialManager.create(a);
			GetGoogleIdOption.Builder ob = new GetGoogleIdOption.Builder()
					.setServerClientId(WEB_CLIENT_ID)
					.setFilterByAuthorizedAccounts(tryAutoSelect)
					.setAutoSelectEnabled(tryAutoSelect);
			GetCredentialRequest req = new GetCredentialRequest.Builder()
					.addCredentialOption(ob.build())
					.build();
			java.util.concurrent.Executor exec = new java.util.concurrent.Executor() {
				@Override
				public void execute(Runnable r) {
					a.runOnUiThread(r);
				}
			};
			cm.getCredentialAsync(req, null, exec,
					new CredentialManagerCallback<GetCredentialResponse, GetCredentialException>() {
						@Override
						public void onResult(GetCredentialResponse res) {
							try {
								Credential cred = res.getCredential();
								if (!GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
										.equals(cred.getType())) {
									emit("sign_in_failed", "credential manager returned no Google ID token");
									return;
								}
								GoogleIdTokenCredential g = GoogleIdTokenCredential.createFrom(cred.getData());
								exchangeToken(g.getIdToken());
							} catch (Exception e) {
								Log.e(TAG, "credential read failed", e);
								emit("sign_in_failed", "credential read failed: " + e.getMessage());
							}
						}

						@Override
						public void onError(GetCredentialException e) {
							// nothing saved and nothing to auto-select: ask him to pick
							if (tryAutoSelect) {
								signInWithCredentialManager(a, false);
								return;
							}
							Log.e(TAG, "credential manager failed", e);
							signInLegacy(a);
						}
					});
		} catch (Throwable t) {
			// no Credential Manager on this device: the old flow still works
			Log.w(TAG, "credential manager unavailable, falling back", t);
			signInLegacy(a);
		}
	}

	private void signInLegacy(final Activity a) {
		a.runOnUiThread(new Runnable() {
			@Override
			public void run() {
				try {
					if (signInClient == null) {
						GoogleSignInOptions gso = new GoogleSignInOptions.Builder(
								GoogleSignInOptions.DEFAULT_SIGN_IN)
								.requestIdToken(WEB_CLIENT_ID)
								.requestEmail()
								.build();
						signInClient = GoogleSignIn.getClient(a, gso);
					}
					a.startActivityForResult(signInClient.getSignInIntent(), RC_SIGN_IN);
				} catch (Exception e) {
					Log.e(TAG, "signIn failed to start", e);
					emit("sign_in_failed", "could not start sign-in: " + e.getMessage());
				}
			}
		});
	}

	@Override
	public void onMainActivityResult(int requestCode, int resultCode, Intent data) {
		if (requestCode != RC_SIGN_IN) {
			return;
		}
		if (resultCode != Activity.RESULT_OK) {
			emit("sign_in_failed", "sign-in cancelled");
			return;
		}
		Task<GoogleSignInAccount> task = GoogleSignIn.getSignedInAccountFromIntent(data);
		try {
			GoogleSignInAccount account = task.getResult(ApiException.class);
			if (account == null || account.getIdToken() == null) {
				emit("sign_in_failed", "no ID token in the sign-in result");
				return;
			}
			exchangeToken(account.getIdToken());
		} catch (ApiException e) {
			Log.e(TAG, "Google sign-in failed", e);
			emit("sign_in_failed", "google sign-in failed: status " + e.getStatusCode() + " " + e.getMessage());
		}
	}

	private void exchangeToken(String idToken) {
		AuthCredential credential = GoogleAuthProvider.getCredential(idToken, null);
		FirebaseAuth.getInstance().signInWithCredential(credential)
				.addOnCompleteListener(new OnCompleteListener<com.google.firebase.auth.AuthResult>() {
					@Override
					public void onComplete(Task<com.google.firebase.auth.AuthResult> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							Log.e(TAG, "firebase credential exchange failed: " + msg);
							emit("sign_in_failed", "firebase sign-in failed: " + msg);
							return;
						}
						FirebaseUser user = t.getResult().getUser();
						if (user == null) {
							emit("sign_in_failed", "firebase returned no user");
							return;
						}
						emitSignedIn(user);
					}
				});
	}

	private void emitSignedIn(final FirebaseUser user) {
		final String uid = user.getUid();
		final String email = user.getEmail() == null ? "" : user.getEmail();
		Log.i(TAG, "signed in as " + email + " uid " + uid);
		emit("signed_in", uid, email);
	}

	@UsedByGodot
	public void signOut() {
		FirebaseAuth.getInstance().signOut();
		final Activity a = getActivity();
		if (a != null) {
			a.runOnUiThread(new Runnable() {
				@Override
				public void run() {
					if (signInClient != null) {
						signInClient.signOut();
					}
				}
			});
		}
	}

	@UsedByGodot
	public String currentUid() {
		FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		return u == null ? "" : u.getUid();
	}

	@UsedByGodot
	public String currentEmail() {
		FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null || u.getEmail() == null) {
			return "";
		}
		return u.getEmail();
	}

	// -------------------------------------------------------------- documents

	/** Write the player's own document. The state string is stored verbatim. */
	@UsedByGodot
	public void writeSelf(final String state) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String uid = u.getUid();
		Map<String, Object> doc = new HashMap<>();
		doc.put("uid", uid);
		doc.put("email", u.getEmail() == null ? "" : u.getEmail());
		doc.put("state", state);
		doc.put("updated_at", FieldValue.serverTimestamp());
		DocumentReference ref = FirebaseFirestore.getInstance()
				.collection(COLLECTION).document(uid);
		ref.set(doc).addOnCompleteListener(new OnCompleteListener<Void>() {
			@Override
			public void onComplete(Task<Void> t) {
				if (t.isSuccessful()) {
					Log.i(TAG, "wrote " + COLLECTION + "/" + uid);
					emit("self_written", COLLECTION + "/" + uid);
				} else {
					String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
					Log.e(TAG, "write failed: " + msg);
					emit("cloud_error", "write failed: " + msg);
				}
			}
		});
	}

	/** Read the player's own document back and hand the fields to Godot. */
	@UsedByGodot
	public void readSelf() {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String uid = u.getUid();
		FirebaseFirestore.getInstance().collection(COLLECTION).document(uid).get()
				.addOnCompleteListener(new OnCompleteListener<DocumentSnapshot>() {
					@Override
					public void onComplete(Task<DocumentSnapshot> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							Log.e(TAG, "read failed: " + msg);
							emit("cloud_error", "read failed: " + msg);
							return;
						}
						DocumentSnapshot doc = t.getResult();
						try {
							JSONObject out = new JSONObject();
							out.put("exists", doc != null && doc.exists());
							out.put("path", COLLECTION + "/" + uid);
							if (doc != null && doc.exists()) {
								Object state = doc.get("state");
								Object email = doc.get("email");
								Object updated = doc.get("updated_at");
								out.put("state", state == null ? "" : String.valueOf(state));
								out.put("email", email == null ? "" : String.valueOf(email));
								out.put("updated_at", updated == null ? "" : String.valueOf(updated));
							}
							emit("self_read", out.toString());
						} catch (Exception e) {
							emit("cloud_error", "could not pack the document: " + e.getMessage());
						}
					}
				});
	}

	// ----------------------------------------------------------------- config
	// One document, config/app, holds the values he can change without shipping
	// a build. Clients read it and cannot write it.

	private static final String CONFIG_DOC = "app";

	// a Firestore value, as the JSON type it actually is
	private static Object jsonValue(Object v) throws Exception {
		if (v == null) return JSONObject.NULL;
		if (v instanceof Number || v instanceof Boolean || v instanceof String) return v;
		if (v instanceof List) {
			JSONArray arr = new JSONArray();
			for (Object o : (List<?>) v) {
				arr.put(jsonValue(o));
			}
			return arr;
		}
		if (v instanceof Map) {
			JSONObject o = new JSONObject();
			for (Map.Entry<?, ?> e : ((Map<?, ?>) v).entrySet()) {
				o.put(String.valueOf(e.getKey()), jsonValue(e.getValue()));
			}
			return o;
		}
		// timestamps and anything else: their string form, which the client also
		// accepts for season_end_at
		return String.valueOf(v);
	}

	@UsedByGodot
	public void loadConfig() {
		// no auth guard: config is readable before sign-in by design, and the
		// tamper screen's download link has to work on an install that never
		// signs in at all
		FirebaseFirestore.getInstance().collection("config").document(CONFIG_DOC).get()
				.addOnCompleteListener(new OnCompleteListener<DocumentSnapshot>() {
					@Override
					public void onComplete(Task<DocumentSnapshot> t) {
						if (!t.isSuccessful() || t.getResult() == null || !t.getResult().exists()) {
							emit("config_loaded", "{}");
							return;
						}
						Map<String, Object> data = t.getResult().getData();
						JSONObject out = new JSONObject();
						try {
							if (data != null) {
								// Types are kept, not stringified. A number that arrives as a
								// string is how a config field silently becomes "not set": the
								// client compares it, fails, and falls back to the default. So
								// numbers go out as numbers, booleans as booleans, and an array
								// of numbers as a real array.
								for (Map.Entry<String, Object> e : data.entrySet()) {
									out.put(e.getKey(), jsonValue(e.getValue()));
								}
							}
						} catch (Exception ex) {
							Log.e(TAG, "config pack failed", ex);
						}
						emit("config_loaded", out.toString());
					}
				});
	}

	// --------------------------------------------------------------- balance
	// The balance in game/<uid> is the truth. Every change is an increment that
	// travels in the same batch as a receipt document named by the caller, so a
	// receipt can be spent once and the rules refuse any write without one.

	private static final String RECEIPTS = "receipts";

	/** Create the player's document if it is missing, then report the balance. */
	@UsedByGodot
	public void loadBalance() {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String uid = u.getUid();
		final DocumentReference ref = FirebaseFirestore.getInstance()
				.collection(COLLECTION).document(uid);
		ref.get().addOnCompleteListener(new OnCompleteListener<DocumentSnapshot>() {
			@Override
			public void onComplete(Task<DocumentSnapshot> t) {
				if (!t.isSuccessful()) {
					String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
					emit("cloud_error", "balance read failed: " + msg);
					return;
				}
				DocumentSnapshot doc = t.getResult();
				if (doc != null && doc.exists()) {
					emitBalance(doc);
					return;
				}
				Map<String, Object> fresh = new HashMap<>();
				fresh.put("uid", uid);
				fresh.put("email", u.getEmail() == null ? "" : u.getEmail());
				fresh.put("gems", 0);
				fresh.put("coins", 0.0);
				// gold is required by the create rule: a document without it is
				// denied, and the player would never get an account
				fresh.put("gold", 0);
				// hold_id and hold_amount are deliberately absent: the create
				// rule rejects them even as null
				fresh.put("updated_at", FieldValue.serverTimestamp());
				ref.set(fresh).addOnCompleteListener(new OnCompleteListener<Void>() {
					@Override
					public void onComplete(Task<Void> t2) {
						if (!t2.isSuccessful()) {
							String msg = t2.getException() == null ? "unknown" : t2.getException().getMessage();
							emit("cloud_error", "could not open the account: " + msg);
							return;
						}
						emit("balance_loaded", 0, 0.0, 0, COLLECTION + "/" + uid);
					}
				});
			}
		});
	}

	private void emitBalance(DocumentSnapshot doc) {
		Object g = doc.get("gems");
		Object c = doc.get("coins");
		Object go = doc.get("gold");
		int gems = g instanceof Number ? ((Number) g).intValue() : 0;
		double coins = c instanceof Number ? ((Number) c).doubleValue() : 0.0;
		int gold = go instanceof Number ? ((Number) go).intValue() : 0;
		// the hold, if one is set: the claim it belongs to and the amount locked
		Object h = doc.get("hold_id");
		Object ha = doc.get("hold_amount");
		String holdId = h == null ? "" : String.valueOf(h);
		double holdAmt = ha instanceof Number ? ((Number) ha).doubleValue() : 0.0;
		emit("hold_loaded", holdId, holdAmt);
		// when the account document was created, in epoch seconds. The document's
		// own metadata, so it is the server's answer and not a field a player can
		// write over.
		try {
			com.google.firebase.Timestamp created = doc.getMetadata().getCreationTime();
			emit("account_created", created == null ? "" : String.valueOf(created.getSeconds()));
		} catch (Exception e) {
			Log.w(TAG, "account creation time unreadable", e);
			emit("account_created", "");
		}
		emit("balance_loaded", gems, (float) coins, gold, doc.getReference().getPath());
	}

	/** Pay a reward: positive increments plus a fresh receipt. */
	@UsedByGodot
	public void credit(int gems, float coins, int gold, String receiptId) {
		writeDelta(gems, coins, gold, receiptId, "earn");
	}

	/** Take a payment: negative increments plus a fresh receipt. */
	@UsedByGodot
	public void spend(int gems, float coins, int gold, String receiptId) {
		writeDelta(-Math.abs(gems), -Math.abs(coins), -Math.abs(gold), receiptId, "spend");
	}

	private void writeDelta(final int gems, final float coins, final int gold, final String receiptId, final String kind) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String uid = u.getUid();
		if (receiptId == null || !receiptId.startsWith(uid + "_")) {
			emit("cloud_error", "receipt must be named " + uid + "_...");
			return;
		}
		FirebaseFirestore db = FirebaseFirestore.getInstance();
		WriteBatch batch = db.batch();

		Map<String, Object> upd = new HashMap<>();
		upd.put("gems", FieldValue.increment(gems));
		upd.put("coins", FieldValue.increment(coins));
		upd.put("gold", FieldValue.increment(gold));
		upd.put("updated_at", FieldValue.serverTimestamp());
		upd.put("receipt", receiptId);
		batch.update(db.collection(COLLECTION).document(uid), upd);

		Map<String, Object> rec = new HashMap<>();
		rec.put("uid", uid);
		rec.put("kind", kind);
		rec.put("at", FieldValue.serverTimestamp());
		batch.set(db.collection(RECEIPTS).document(receiptId), rec);

		batch.commit().addOnCompleteListener(new OnCompleteListener<Void>() {
			@Override
			public void onComplete(Task<Void> t) {
				if (!t.isSuccessful()) {
					String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
					Log.e(TAG, "credit failed: " + msg);
					if (msg != null && msg.contains("PERMISSION_DENIED")) {
						// the commonest reason is a withdrawal hold: the balance
						// is locked until the claim is settled
						emit("cloud_error", "blocked: a withdrawal is still open");
						return;
					}
					emit("cloud_error", "credit failed: " + msg);
					return;
				}
				Log.i(TAG, "credited " + gems + " gems / " + coins + " coins on " + receiptId);
				emit("credit_done", receiptId, gems, coins);
				loadBalance();
			}
		});
	}

	// ------------------------------------------------------------------ board
	// The live board: one entry per player per season, written by that player,
	// readable by everyone, ordered by stars. The number is written by the
	// phone, which is the honest weak point; the rules keep the document down to
	// a name and a star count so nothing else can ride along in it. The season
	// end freezes a copy under seasons/<id> from the console, and that copy, not
	// this one, is what pays.

	private static final String BOARD = "board";

	@UsedByGodot
	public void writeBoardEntry(String season, String name, int stars) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String s = (season == null || season.isEmpty()) ? "s1" : season;
		Map<String, Object> doc = new HashMap<>();
		String nm = name == null ? "" : name;
		if (nm.length() > 40) nm = nm.substring(0, 40);
		doc.put("name", nm);
		doc.put("stars", stars);
		doc.put("updated_at", FieldValue.serverTimestamp());
		FirebaseFirestore.getInstance().collection(BOARD).document(s).collection("entries")
				.document(u.getUid()).set(doc)
				.addOnCompleteListener(new OnCompleteListener<Void>() {
					@Override
					public void onComplete(Task<Void> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							emit("cloud_error", "board write failed: " + msg);
							return;
						}
						emit("board_written", s);
					}
				});
	}

	/** The top of the board, as stored, in order. Never invented, never sorted here. */
	@UsedByGodot
	public void loadBoard(String season) {
		final String s = (season == null || season.isEmpty()) ? "s1" : season;
		FirebaseFirestore.getInstance().collection(BOARD).document(s).collection("entries")
				.orderBy("stars", Query.Direction.DESCENDING).limit(100).get()
				.addOnCompleteListener(new OnCompleteListener<QuerySnapshot>() {
					@Override
					public void onComplete(Task<QuerySnapshot> t) {
						if (!t.isSuccessful() || t.getResult() == null) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							emit("cloud_error", "board read failed: " + msg);
							emit("board_loaded", s, "[]");
							return;
						}
						JSONArray rows = new JSONArray();
						int rank = 0;
						for (DocumentSnapshot d : t.getResult().getDocuments()) {
							rank++;
							JSONObject o = new JSONObject();
							try {
								o.put("rank", rank);
								o.put("uid", d.getId());
								Object nm = d.get("name");
								o.put("name", nm == null ? "" : String.valueOf(nm));
								Object st = d.get("stars");
								o.put("stars", st instanceof Number ? ((Number) st).intValue() : 0);
							} catch (Exception ex) {
								Log.e(TAG, "board row failed", ex);
							}
							rows.put(o);
						}
						emit("board_loaded", s, rows.toString());
					}
				});
	}

	// ------------------------------------------------------------ withdrawals
	// A request, never a payment. One document, written once by its owner, in
	// the fixed shape the rules allow. The app cannot mark it paid and cannot
	// change it afterwards; he pays from the console against the live balance.

	private static final String WITHDRAWALS = "withdrawals";

	@UsedByGodot
	public void requestWithdrawal(String kind, double amount, String currency, String method, String details,
			double balanceAtClaim) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String uid = u.getUid();
		final String id = uid + "_" + System.currentTimeMillis();
		FirebaseFirestore db = FirebaseFirestore.getInstance();
		WriteBatch batch = db.batch();

		Map<String, Object> doc = new HashMap<>();
		doc.put("uid", uid);
		doc.put("kind", kind == null ? "" : kind);
		doc.put("amount", amount);
		doc.put("currency", currency == null ? "" : currency);
		doc.put("method", method == null ? "" : method);
		doc.put("details", details == null ? "" : details);
		doc.put("status", "pending");
		// the balance as the app saw it when the claim was made, kept so a
		// settlement can be checked against the claim itself
		doc.put("balance_at_claim", balanceAtClaim);
		doc.put("requested_at", FieldValue.serverTimestamp());
		batch.set(db.collection(WITHDRAWALS).document(id), doc);

		// the hold: the claim and the lock on the balance go in one commit, and
		// the rules refuse either without the other. The balance is not touched.
		Map<String, Object> hold = new HashMap<>();
		hold.put("hold_id", id);
		hold.put("hold_amount", amount);
		hold.put("updated_at", FieldValue.serverTimestamp());
		batch.update(db.collection(COLLECTION).document(uid), hold);

		batch.commit().addOnCompleteListener(new OnCompleteListener<Void>() {
			@Override
			public void onComplete(Task<Void> t) {
				if (!t.isSuccessful()) {
					String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
					emit("cloud_error", "withdrawal failed: " + msg);
					return;
				}
				emit("withdrawal_sent", id);
			}
		});
	}

	// the player changing his mind: the claim goes and the hold comes off in
	// the same commit, which is the only way the release rule accepts
	@UsedByGodot
	public void cancelWithdrawal(String id) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		if (id == null || !id.startsWith(u.getUid() + "_")) {
			emit("cloud_error", "that claim is not yours");
			return;
		}
		FirebaseFirestore db = FirebaseFirestore.getInstance();
		WriteBatch batch = db.batch();
		batch.delete(db.collection(WITHDRAWALS).document(id));
		Map<String, Object> clear = new HashMap<>();
		clear.put("hold_id", "");
		clear.put("hold_amount", 0);
		clear.put("updated_at", FieldValue.serverTimestamp());
		batch.update(db.collection(COLLECTION).document(u.getUid()), clear);
		batch.commit().addOnCompleteListener(new OnCompleteListener<Void>() {
			@Override
			public void onComplete(Task<Void> t) {
				if (!t.isSuccessful()) {
					String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
					emit("cloud_error", "cancel failed: " + msg);
					return;
				}
				emit("withdrawal_cancelled", id);
				loadBalance();
			}
		});
	}

	// the player's own claims, newest first, for the two logs in Settings. This
	// reads and nothing else: a claim is written once, by requestWithdrawal, and
	// is only ever settled from the console.
	@UsedByGodot
	public void loadWithdrawals() {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		FirebaseFirestore.getInstance().collection(WITHDRAWALS)
				.whereEqualTo("uid", u.getUid())
				.get()
				.addOnCompleteListener(new OnCompleteListener<QuerySnapshot>() {
					@Override
					public void onComplete(Task<QuerySnapshot> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							emit("cloud_error", "withdrawal history failed: " + msg);
							return;
						}
						JSONArray rows = new JSONArray();
						for (QueryDocumentSnapshot d : t.getResult()) {
							try {
								JSONObject o = new JSONObject();
								o.put("id", d.getId());
								o.put("kind", d.getString("kind") == null ? "" : d.getString("kind"));
								Object amt = d.get("amount");
								o.put("amount", amt instanceof Number ? ((Number) amt).doubleValue() : 0.0);
								o.put("currency", d.getString("currency") == null ? "" : d.getString("currency"));
								o.put("method", d.getString("method") == null ? "" : d.getString("method"));
								o.put("status", d.getString("status") == null ? "" : d.getString("status"));
								Timestamp req = d.getTimestamp("requested_at");
								o.put("requested_at", req == null ? 0L : req.getSeconds());
								Timestamp paid = d.getTimestamp("paid_at");
								o.put("paid_at", paid == null ? 0L : paid.getSeconds());
								o.put("receipt", d.getString("receipt") == null ? "" : d.getString("receipt"));
								rows.put(o);
							} catch (Exception ex) {
								Log.e(TAG, "claim row failed", ex);
							}
						}
						emit("withdrawals_loaded", rows.toString());
					}
				});
	}

	// ------------------------------------------------------------- referrals
	// An invite travels as a code in a link. The inviter publishes the code once,
	// the invited player attaches it once at sign-up, and after that only the
	// console can change the record: the app can read its own invites and nothing
	// else. The money is not moved here at all - the 500 is paid by the console
	// when the invited player finishes that day's tasks, which is a fact only the
	// backend can establish.
	private static final String CODES = "codes";
	private static final String REFERRALS = "referrals";

	@UsedByGodot
	public void writeCode(final String code) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String c = code == null ? "" : code.trim().toUpperCase();
		if (c.length() < 4) {
			emit("cloud_error", "code too short");
			return;
		}
		Map<String, Object> doc = new HashMap<>();
		doc.put("uid", u.getUid());
		doc.put("created_at", FieldValue.serverTimestamp());
		FirebaseFirestore.getInstance().collection(CODES).document(c).set(doc)
				.addOnCompleteListener(new OnCompleteListener<Void>() {
					@Override
					public void onComplete(Task<Void> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							emit("cloud_error", "code publish failed: " + msg);
							return;
						}
						emit("code_written", c);
					}
				});
	}

	// the invitee's side, once, at sign-up. The document id is the invitee's own
	// uid, so a person can be attributed to exactly one inviter for ever: a second
	// attach finds the document already there and is refused by the rules.
	@UsedByGodot
	public void attachInvite(final String code, final String name) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		final String c = code == null ? "" : code.trim().toUpperCase();
		if (c.length() < 4) {
			emit("invite_attached", "");
			return;
		}
		final FirebaseFirestore db = FirebaseFirestore.getInstance();
		db.collection(CODES).document(c).get()
				.addOnCompleteListener(new OnCompleteListener<DocumentSnapshot>() {
					@Override
					public void onComplete(Task<DocumentSnapshot> t) {
						if (!t.isSuccessful() || t.getResult() == null || !t.getResult().exists()) {
							emit("invite_attached", "");
							return;
						}
						String inviter = t.getResult().getString("uid");
						if (inviter == null || inviter.equals(u.getUid())) {
							emit("invite_attached", "");
							return;
						}
						Map<String, Object> doc = new HashMap<>();
						doc.put("inviter", inviter);
						doc.put("invitee", u.getUid());
						doc.put("code", c);
						doc.put("name", name == null ? "" : name);
						doc.put("status", "pending");
						doc.put("created_at", FieldValue.serverTimestamp());
						db.collection(REFERRALS).document(u.getUid()).set(doc)
								.addOnCompleteListener(new OnCompleteListener<Void>() {
									@Override
									public void onComplete(Task<Void> t2) {
										if (!t2.isSuccessful()) {
											emit("invite_attached", "");
											return;
										}
										emit("invite_attached", "pending");
									}
								});
					}
				});
	}

	// vortx://invite?code=XXXX, the link the invite page opens the app with. The
	// code is read from the launching intent and handed to GDScript, which treats
	// it exactly like a typed one: saved, then attached once.
	@UsedByGodot
	public String initialInvite() {
		try {
			Activity a = getActivity();
			if (a == null) {
				return "";
			}
			Intent it = a.getIntent();
			if (it == null || it.getData() == null) {
				return "";
			}
			Uri d = it.getData();
			if (!"vortx".equals(d.getScheme()) || !"invite".equals(d.getHost())) {
				return "";
			}
			String code = d.getQueryParameter("code");
			return code == null ? "" : code.trim();
		} catch (Exception e) {
			Log.e(TAG, "initial invite failed", e);
			return "";
		}
	}

	// the invitee's own referral document, if it exists. The app asks this before
	// retrying an attach, so a retry stops the moment the invite has landed.
	@UsedByGodot
	public void loadMyInvite() {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("my_invite_loaded", "");
			return;
		}
		FirebaseFirestore.getInstance().collection(REFERRALS).document(u.getUid()).get()
				.addOnCompleteListener(new OnCompleteListener<DocumentSnapshot>() {
					@Override
					public void onComplete(Task<DocumentSnapshot> t) {
						if (!t.isSuccessful() || t.getResult() == null || !t.getResult().exists()) {
							emit("my_invite_loaded", "");
							return;
						}
						String st = t.getResult().getString("status");
						emit("my_invite_loaded", st == null ? "pending" : st);
					}
				});
	}

	@UsedByGodot
	public void loadReferrals() {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		FirebaseFirestore.getInstance().collection(REFERRALS)
				.whereEqualTo("inviter", u.getUid())
				.get()
				.addOnCompleteListener(new OnCompleteListener<QuerySnapshot>() {
					@Override
					public void onComplete(Task<QuerySnapshot> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							emit("cloud_error", "referrals failed: " + msg);
							return;
						}
						JSONArray rows = new JSONArray();
						for (QueryDocumentSnapshot d : t.getResult()) {
							try {
								JSONObject o = new JSONObject();
								o.put("uid", d.getString("invitee") == null ? "" : d.getString("invitee"));
								o.put("name", d.getString("name") == null ? "" : d.getString("name"));
								o.put("status", d.getString("status") == null ? "pending" : d.getString("status"));
								Timestamp at = d.getTimestamp("created_at");
								o.put("created_at", at == null ? 0L : at.getSeconds());
								rows.put(o);
							} catch (Exception ex) {
								Log.e(TAG, "referral row failed", ex);
							}
						}
						emit("referrals_loaded", rows.toString());
					}
				});
	}

	// --------------------------------------------------------------- progress
	// The things that have to survive a reinstall: which tasks are done today,
	// which are retired, the chests, the referral code. One document per player,
	// owned by that player. It is not money, so it does not go through the balance
	// path; the balance stays the only thing the receipt scheme guards.
	private static final String PROGRESS = "progress";

	@UsedByGodot
	public void loadProgress() {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		FirebaseFirestore.getInstance().collection(PROGRESS).document(u.getUid()).get()
				.addOnCompleteListener(new OnCompleteListener<DocumentSnapshot>() {
					@Override
					public void onComplete(Task<DocumentSnapshot> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							emit("cloud_error", "progress read failed: " + msg);
							emit("progress_loaded", "");
							return;
						}
						DocumentSnapshot d = t.getResult();
						if (d == null || !d.exists()) {
							emit("progress_loaded", "");
							return;
						}
						Object data = d.get("data");
						emit("progress_loaded", data == null ? "" : String.valueOf(data));
					}
				});
	}

	@UsedByGodot
	public void writeProgress(String json) {
		final FirebaseUser u = FirebaseAuth.getInstance().getCurrentUser();
		if (u == null) {
			emit("cloud_error", "not signed in");
			return;
		}
		Map<String, Object> doc = new HashMap<>();
		doc.put("uid", u.getUid());
		doc.put("data", json == null ? "{}" : json);
		doc.put("updated_at", FieldValue.serverTimestamp());
		FirebaseFirestore.getInstance().collection(PROGRESS).document(u.getUid())
				.set(doc, com.google.firebase.firestore.SetOptions.merge())
				.addOnCompleteListener(new OnCompleteListener<Void>() {
					@Override
					public void onComplete(Task<Void> t) {
						if (!t.isSuccessful()) {
							String msg = t.getException() == null ? "unknown" : t.getException().getMessage();
							emit("cloud_error", "progress write failed: " + msg);
							return;
						}
						emit("progress_written", u.getUid());
					}
				});
	}

	// ------------------------------------------------------- signature check
	// A speed bump, not a wall: it catches a copy of the app repackaged and
	// signed with another key, and it does nothing against someone who patches
	// this method out. It emits the actual certificate hash so a build with no
	// expected value can still report what it is.
	@UsedByGodot
	public void checkSignature(String expected) {
		Activity a = getActivity();
		if (a == null) {
			emit("signature_checked", "no activity");
			return;
		}
		String actual = "";
		try {
			android.content.pm.PackageInfo pi = a.getPackageManager()
					.getPackageInfo(a.getPackageName(),
							android.content.pm.PackageManager.GET_SIGNATURES);
			byte[] cert = pi.signatures[0].toByteArray();
			java.security.MessageDigest md = java.security.MessageDigest.getInstance("SHA-256");
			byte[] d = md.digest(cert);
			StringBuilder sb = new StringBuilder();
			for (byte b : d) {
				sb.append(String.format("%02x", b));
			}
			actual = sb.toString();
		} catch (Exception e) {
			Log.e(TAG, "signature read failed", e);
			emit("signature_checked", "unreadable");
			return;
		}
		// a comma-separated list: his own keystore for the builds he installs
		// himself, Play's certificate for the same app once it is published
		String want = expected == null ? "" : expected.trim().toLowerCase();
		if (want.isEmpty()) {
			emit("signature_checked", actual);
			return;
		}
		for (String one : want.split(",")) {
			if (one.trim().equals(actual)) {
				emit("signature_checked", "ok");
				return;
			}
		}
		emit("signature_checked", actual);
	}

	// ------------------------------------------------------------------ utils

	private void emit(final String signal, final Object... args) {
		runOnUiThread(new Runnable() {
			@Override
			public void run() {
				emitSignal(signal, args);
			}
		});
	}
}
