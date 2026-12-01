"""Koovu account: Supabase auth + settings sync.

Security model:
  - Auth: Supabase GoTrue, passwordless. We email a 6-digit code and the
    user types it back into Koovu. There are no passwords anywhere.
  - Settings (hotkey, dictionary, ...) sync as plain JSON, protected by
    Postgres Row Level Security (each user can only reach their own row).
  - API keys (Groq/Deepgram) never leave this Mac. Each device keeps its own.
"""

import json
import os
import threading
import time

import requests

SUPABASE_URL = "https://kvvdscjpyvodmnuuqwul.supabase.co"
SUPABASE_KEY = "sb_publishable_7oxx8MZkg643zsF2Uj5BIw_9PodxF8i"
AUTH_URL = f"{SUPABASE_URL}/auth/v1"
REST_URL = f"{SUPABASE_URL}/rest/v1"

SESSION_PATH = os.path.join(os.path.expanduser("~"), ".koovu", "session.json")

# Config fields that sync across devices (API keys and onboarded/sample_rate
# stay per-device).
SYNC_FIELDS = ["hotkey", "mode", "language", "engine", "local_model",
               "deepgram_language", "output_style", "custom_vocabulary",
               "corrections", "cleanup", "cleanup_level", "sounds",
               "max_seconds", "llm_model", "auto_learn", "learned",
               "learn_blocked"]

FRIENDLY_ERRORS = {
    "otp_expired": "That code is wrong or has expired. Check the email or send a new one.",
    "otp_disabled": "There's no Koovu account with this email yet. Create one instead.",
    "over_email_send_rate_limit": "Too many codes requested. Wait a minute, then try again.",
}

_lock = threading.Lock()


# ----------------------------------------------------------- session store --

def _load_session():
    raw = secret_get("session")
    if raw:
        try:
            return json.loads(raw)
        except Exception:
            return None
    try:
        with open(SESSION_PATH) as f:
            sess = json.load(f)
    except Exception:
        return None
    if sess:
        _save_session(sess)
    return sess


# API keys and the sign-in session. Hashing would throw the value away,
# and Koovu still has to send the key, so the Mac Keychain holds it.
_KEYCHAIN_SERVICE = "app.koovu.mac"


def _security():
    if getattr(_security, "libs", None):
        return _security.libs
    import ctypes
    from ctypes import POINTER, byref, c_char_p, c_int32, c_long, c_uint32, c_void_p
    sec = ctypes.cdll.LoadLibrary("/System/Library/Frameworks/Security.framework/Security")
    cf = ctypes.cdll.LoadLibrary("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
    cf.CFStringCreateWithCString.restype = c_void_p
    cf.CFStringCreateWithCString.argtypes = [c_void_p, c_char_p, c_uint32]
    cf.CFDataCreate.restype = c_void_p
    cf.CFDataCreate.argtypes = [c_void_p, c_char_p, c_long]
    cf.CFDictionaryCreate.restype = c_void_p
    cf.CFDictionaryCreate.argtypes = [
        c_void_p, POINTER(c_void_p), POINTER(c_void_p), c_long, c_void_p, c_void_p]
    cf.CFDataGetLength.restype = c_long
    cf.CFDataGetLength.argtypes = [c_void_p]
    cf.CFDataGetBytePtr.restype = POINTER(ctypes.c_char)
    cf.CFDataGetBytePtr.argtypes = [c_void_p]
    sec.SecItemAdd.restype = c_int32
    sec.SecItemAdd.argtypes = [c_void_p, c_void_p]
    sec.SecItemDelete.restype = c_int32
    sec.SecItemDelete.argtypes = [c_void_p]
    sec.SecItemCopyMatching.restype = c_int32
    sec.SecItemCopyMatching.argtypes = [c_void_p, POINTER(c_void_p)]
    _security.libs = (sec, cf, c_void_p, byref)
    return _security.libs


def _cf_const(lib, name):
    from ctypes import c_void_p
    return c_void_p.in_dll(lib, name)


def _cfstr(cf, text):
    return cf.CFStringCreateWithCString(None, text.encode(), 0x08000100)


def _cfdata(cf, raw):
    from ctypes import c_char_p
    buf = c_char_p(raw)
    return cf.CFDataCreate(None, buf, len(raw))


def _cfdict(cf, pairs):
    from ctypes import c_void_p
    n = len(pairs)
    keys = (c_void_p * n)(*(k for k, _ in pairs))
    vals = (c_void_p * n)(*(v for _, v in pairs))
    return cf.CFDictionaryCreate(
        None, keys, vals, n,
        _cf_const(cf, "kCFTypeDictionaryKeyCallBacks"),
        _cf_const(cf, "kCFTypeDictionaryValueCallBacks"))


def _key_query(name):
    sec, cf, _, _ = _security()
    return _cfdict(cf, [
        (_cf_const(sec, "kSecClass"), _cf_const(sec, "kSecClassGenericPassword")),
        (_cf_const(sec, "kSecAttrService"), _cfstr(cf, _KEYCHAIN_SERVICE)),
        (_cf_const(sec, "kSecAttrAccount"), _cfstr(cf, name)),
    ])


def secret_get(name):
    """Read one secret from the Keychain. Empty string if it is absent."""
    try:
        sec, cf, c_void_p, byref = _security()
        query = _cfdict(cf, [
            (_cf_const(sec, "kSecClass"), _cf_const(sec, "kSecClassGenericPassword")),
            (_cf_const(sec, "kSecAttrService"), _cfstr(cf, _KEYCHAIN_SERVICE)),
            (_cf_const(sec, "kSecAttrAccount"), _cfstr(cf, name)),
            (_cf_const(sec, "kSecReturnData"), _cf_const(cf, "kCFBooleanTrue")),
            (_cf_const(sec, "kSecMatchLimit"), _cf_const(sec, "kSecMatchLimitOne")),
        ])
        out = c_void_p()
        if sec.SecItemCopyMatching(query, byref(out)) != 0 or not out:
            return ""
        n = cf.CFDataGetLength(out)
        return ctypes_bytes(cf, out, n).decode("utf-8", "replace")
    except Exception:
        return ""


def ctypes_bytes(cf, data, n):
    import ctypes
    return ctypes.string_at(cf.CFDataGetBytePtr(data), n)


def secret_set(name, value):
    """Store one secret in the Keychain. True when the write landed."""
    try:
        sec, cf, _, _ = _security()
        sec.SecItemDelete(_key_query(name))
        if not value:
            return True
        item = _cfdict(cf, [
            (_cf_const(sec, "kSecClass"), _cf_const(sec, "kSecClassGenericPassword")),
            (_cf_const(sec, "kSecAttrService"), _cfstr(cf, _KEYCHAIN_SERVICE)),
            (_cf_const(sec, "kSecAttrAccount"), _cfstr(cf, name)),
            (_cf_const(sec, "kSecValueData"), _cfdata(cf, value.encode())),
            (_cf_const(sec, "kSecAttrAccessible"),
             _cf_const(sec, "kSecAttrAccessibleAfterFirstUnlock")),
        ])
        return sec.SecItemAdd(item, None) == 0
    except Exception:
        return False


def _save_session(sess):
    raw = json.dumps(sess)
    if secret_set("session", raw):
        try:
            os.remove(SESSION_PATH)
        except FileNotFoundError:
            pass
        return
    os.makedirs(os.path.dirname(SESSION_PATH), exist_ok=True)
    with open(SESSION_PATH, "w") as f:
        json.dump(sess, f, indent=2)
    os.chmod(SESSION_PATH, 0o600)


def _clear_session():
    secret_set("session", "")
    try:
        os.remove(SESSION_PATH)
    except FileNotFoundError:
        pass


# -------------------------------------------------------------- auth calls --

def _headers(access_token=None):
    h = {"apikey": SUPABASE_KEY, "Content-Type": "application/json"}
    if access_token:
        h["Authorization"] = f"Bearer {access_token}"
    return h


def _error_text(r):
    try:
        data = r.json()
    except Exception:
        return r.text
    if str(data.get("msg", "")).startswith("Error sending"):
        return "We couldn't email a code to this address. Check it, or use a different email."
    return (FRIENDLY_ERRORS.get(data.get("error_code"))
            or data.get("msg") or data.get("error_description")
            or data.get("message") or r.text)


def send_code(email, create=False, profile=None):
    """Email a 6-digit sign-in code. With create=False an unknown email fails
    instead of making a new account. profile: optional dict of user metadata
    (first_name, last_name, phone) for new accounts."""
    body = {"email": email, "create_user": bool(create)}
    if create and profile:
        body["data"] = {k: v for k, v in profile.items() if v}
    r = requests.post(f"{AUTH_URL}/otp", headers=_headers(),
                      json=body, timeout=15)
    if r.status_code >= 400:
        return {"ok": False, "error": _error_text(r)}
    return {"ok": True}


def verify_code(email, code):
    r = requests.post(f"{AUTH_URL}/verify", headers=_headers(),
                      json={"type": "email", "email": email, "token": code},
                      timeout=15)
    if r.status_code >= 400:
        return {"ok": False, "error": _error_text(r)}
    tok = r.json()
    sess = {
        "access_token": tok["access_token"],
        "refresh_token": tok["refresh_token"],
        "expires_at": time.time() + tok.get("expires_in", 3600) - 60,
        "email": tok.get("user", {}).get("email") or email,
        "user_id": tok.get("user", {}).get("id", ""),
    }
    _save_session(sess)
    user = tok.get("user") or {}
    meta = user.get("user_metadata") or {}
    full = str(meta.get("full_name") or meta.get("name") or "").split()
    first = str(meta.get("first_name") or (full[0] if full else "")).strip()
    last = str(meta.get("last_name") or " ".join(full[1:])).strip()
    birthday = str(meta.get("birthday") or "").strip()
    return {"ok": True, "email": sess["email"],
            "profile": {"first_name": first, "last_name": last,
                        "birthday": birthday},
            "returning": bool(first)}


def sign_out():
    sess = _load_session()
    if sess:
        try:
            requests.post(f"{AUTH_URL}/logout",
                          headers=_headers(sess["access_token"]), timeout=10)
        except Exception:
            pass
    _clear_session()
    return {"ok": True}


def _refresh(sess):
    r = requests.post(f"{AUTH_URL}/token?grant_type=refresh_token",
                      headers=_headers(),
                      json={"refresh_token": sess["refresh_token"]},
                      timeout=15)
    if r.status_code >= 400:
        _clear_session()
        return None
    tok = r.json()
    sess.update({
        "access_token": tok["access_token"],
        "refresh_token": tok["refresh_token"],
        "expires_at": time.time() + tok.get("expires_in", 3600) - 60,
    })
    _save_session(sess)
    return sess


def current_session():
    """Valid session or None. Auto-refreshes expired tokens."""
    with _lock:
        sess = _load_session()
        if not sess:
            return None
        if time.time() > sess.get("expires_at", 0):
            sess = _refresh(sess)
        return sess


def status():
    sess = current_session()
    if not sess:
        return {"signed_in": False}
    return {"signed_in": True, "email": sess.get("email", "")}


def update_profile(profile):
    """Store name and birthday on the signed-in account. No-op if signed out."""
    sess = current_session()
    if not sess:
        return {"ok": False, "error": "not signed in"}
    data = {k: v for k, v in (profile or {}).items() if v}
    if not data:
        return {"ok": True}
    r = requests.put(f"{AUTH_URL}/user", headers=_headers(sess["access_token"]),
                     json={"data": data}, timeout=15)
    if r.status_code >= 400:
        return {"ok": False, "error": _error_text(r)}
    return {"ok": True}


# -------------------------------------------------------------------- sync --

def push(cfg):
    """Upload current settings. Returns dict."""
    sess = current_session()
    if not sess:
        return {"ok": False, "error": "not signed in"}
    settings = {k: cfg.get(k) for k in SYNC_FIELDS if k in cfg}
    row = {"user_id": sess["user_id"], "settings": settings}
    r = requests.post(
        f"{REST_URL}/user_settings",
        headers={**_headers(sess["access_token"]),
                 "Prefer": "resolution=merge-duplicates"},
        json=row, timeout=15)
    if r.status_code >= 400:
        return {"ok": False, "error": r.text[:200]}
    push_keys(cfg)
    return {"ok": True}


def push_keys(cfg):
    """Upload API keys encrypted. Empty fields are left as they are."""
    sess = current_session()
    if not sess:
        return {"ok": False, "error": "not signed in"}
    payload = {}
    for name in ("groq_api_key", "deepgram_api_key"):
        value = str(cfg.get(name) or "")
        if value:
            payload[name] = value
    if not payload:
        return {"ok": True, "skipped": True}
    r = requests.post(
        f"{REST_URL}/rpc/save_my_api_keys",
        headers=_headers(sess["access_token"]),
        json={"payload": payload}, timeout=15)
    if r.status_code >= 400:
        return {"ok": False, "error": f"key sync {r.status_code}"}
    return {"ok": True}


def pull_keys():
    """Decrypted API keys for this signed-in user, or an empty dict."""
    sess = current_session()
    if not sess:
        return {"ok": False, "error": "not signed in"}
    r = requests.post(
        f"{REST_URL}/rpc/my_api_keys",
        headers=_headers(sess["access_token"]),
        json={}, timeout=15)
    if r.status_code >= 400:
        return {"ok": False, "error": f"key sync {r.status_code}"}
    data = r.json() if r.content else {}
    if not isinstance(data, dict):
        data = {}
    return {"ok": True, "keys": data}


def push_async(cfg):
    threading.Thread(target=lambda: push(dict(cfg)), daemon=True).start()


def pull():
    """Fetch remote settings. Returns {ok, settings}; settings is None if
    nothing has been synced yet."""
    sess = current_session()
    if not sess:
        return {"ok": False, "error": "not signed in"}
    r = requests.get(f"{REST_URL}/user_settings?select=settings",
                     headers=_headers(sess["access_token"]), timeout=15)
    if r.status_code >= 400:
        return {"ok": False, "error": r.text[:200]}
    rows = r.json()
    if not rows:
        return {"ok": True, "settings": None}
    return {"ok": True, "settings": rows[0].get("settings") or {}}
