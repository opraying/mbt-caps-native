///|
/// Encrypted browser secret storage (`WebEncryptedSecretStore`: WebCrypto
/// non-extractable `CryptoKey` DEK wrapping in IndexedDB + synchronous
/// AES-256-GCM authenticated ciphertext in `localStorage`) and WebAuthn
/// Passkey / Biometrics drivers (`WebAuthDriver` + `WebAuthnBiometricDriver`).

///|
extern "js" fn js_web_hydrate_wrapped_dek_async(
  app_id : String,
  on_dek : (Bytes) -> Unit,
) -> Unit =
  #| (appId, onDek) => {
  #|   (async () => {
  #|     try {
  #|       if (typeof indexedDB === "undefined" || typeof globalThis === "undefined" || !globalThis.crypto || !globalThis.crypto.subtle) {
  #|         onDek(new Uint8Array(0));
  #|         return;
  #|       }
  #|       const dbName = "app-keystore:" + String(appId);
  #|       const db = await new Promise((resolve, reject) => {
  #|         const req = indexedDB.open(dbName, 1);
  #|         req.onupgradeneeded = () => {
  #|           const d = req.result;
  #|           if (!d.objectStoreNames.contains("keys")) d.createObjectStore("keys");
  #|         };
  #|         req.onsuccess = () => resolve(req.result);
  #|         req.onerror = () => reject(req.error);
  #|       });
  #|       const getItem = (k) => new Promise((resolve, reject) => {
  #|         const tx = db.transaction("keys", "readonly");
  #|         const req = tx.objectStore("keys").get(k);
  #|         req.onsuccess = () => resolve(req.result);
  #|         req.onerror = () => reject(req.error);
  #|       });
  #|       const putItem = (k, v) => new Promise((resolve, reject) => {
  #|         const tx = db.transaction("keys", "readwrite");
  #|         tx.objectStore("keys").put(v, k);
  #|         tx.oncomplete = () => resolve();
  #|         tx.onerror = () => reject(tx.error);
  #|       });
  #|       let kek = await getItem("kek");
  #|       if (!kek) {
  #|         kek = await globalThis.crypto.subtle.generateKey(
  #|           { name: "AES-GCM", length: 256 },
  #|           false,
  #|           ["encrypt", "decrypt"]
  #|         );
  #|         await putItem("kek", kek);
  #|       }
  #|       const wrapped = await getItem("wrapped_dek");
  #|       if (wrapped && wrapped.iv && wrapped.ct) {
  #|         try {
  #|           const pt = await globalThis.crypto.subtle.decrypt(
  #|             { name: "AES-GCM", iv: wrapped.iv },
  #|             kek,
  #|             wrapped.ct
  #|           );
  #|           const dek = new Uint8Array(pt);
  #|           if (dek.length === 32) { onDek(dek); return; }
  #|         } catch {}
  #|       }
  #|       const freshDek = new Uint8Array(32);
  #|       globalThis.crypto.getRandomValues(freshDek);
  #|       const iv = new Uint8Array(12);
  #|       globalThis.crypto.getRandomValues(iv);
  #|       const ct = new Uint8Array(
  #|         await globalThis.crypto.subtle.encrypt({ name: "AES-GCM", iv }, kek, freshDek)
  #|       );
  #|       await putItem("wrapped_dek", { iv, ct });
  #|       onDek(freshDek);
  #|     } catch {
  #|       onDek(new Uint8Array(0));
  #|     }
  #|   })();
  #| }

///|
/// Synchronous authenticated AES-256-GCM secret store backed by a 32-byte DEK
/// wrapped in IndexedDB via a non-extractable WebCrypto `CryptoKey` when running
/// in a browser. Ciphertext is stored as `"enc:v1:<hex(iv||ct_tag)>"` (never plaintext).
pub struct WebEncryptedSecretStore {
  priv app_id : String
  priv headless : Bool
  priv mut dek : Bytes
  priv mem_store : Map[String, String]
}

///|
pub fn WebEncryptedSecretStore::new(
  app_id~ : String,
  headless~ : Bool = false,
) -> WebEncryptedSecretStore {
  let rand_dek = js_web_get_random_values(32)
  let dek = if rand_dek.length() == 32 {
    rand_dek
  } else if headless {
    @caps_crypto.sha256_bytes(@utf8.encode("app-headless-dek:" + app_id))
  } else {
    b""
  }
  { app_id, headless, dek, mem_store: Map([]), }
}

///|
/// Asynchronously hydrate or create the IndexedDB WebCrypto-wrapped 256-bit DEK.
pub async fn WebEncryptedSecretStore::open_and_hydrate(
  app_id : String,
) -> WebEncryptedSecretStore {
  let store = WebEncryptedSecretStore::new(app_id~, headless=false)
  let bag = @JsRuntime.Promise::with_resolvers()
  js_web_hydrate_wrapped_dek_async(app_id, fn(dek) {
    if dek.length() == 32 {
      store.dek = dek
    }
    ignore(bag["resolve"].invoke([@JsRuntime.any(true)]))
  })
  let p : @JsRuntime.Promise[@JsRuntime.Any] = @JsRuntime.from_any(
    bag["promise"],
  )
  ignore(p.wait()) catch {
    _ => ()
  }
  store
}

///|
fn WebEncryptedSecretStore::storage_key(
  self : WebEncryptedSecretStore,
  key : String,
) -> String {
  "app:m3:\{self.app_id}:sec_v1:\{key}"
}

///|
fn WebEncryptedSecretStore::read_raw(
  self : WebEncryptedSecretStore,
  storage_key : String,
) -> String? {
  if web_has_local_storage() {
    @Storage.safe_storage_get(storage_key)
  } else {
    self.mem_store.get(storage_key)
  }
}

///|
fn WebEncryptedSecretStore::write_raw(
  self : WebEncryptedSecretStore,
  storage_key : String,
  val : String,
) -> Unit {
  if web_has_local_storage() {
    @Storage.safe_storage_set(storage_key, val)
  } else {
    self.mem_store.set(storage_key, val)
  }
}

///|
fn WebEncryptedSecretStore::delete_raw(
  self : WebEncryptedSecretStore,
  storage_key : String,
) -> Bool {
  if web_has_local_storage() {
    let had = @Storage.safe_storage_get(storage_key) is Some(_)
    @Storage.safe_storage_remove(storage_key)
    had
  } else {
    let had = self.mem_store.contains(storage_key)
    self.mem_store.remove(storage_key)
    had
  }
}

///|
pub fn WebEncryptedSecretStore::raw_ciphertext_for_test(
  self : WebEncryptedSecretStore,
  key : String,
) -> String? {
  self.read_raw(self.storage_key(key))
}

///|
pub fn WebEncryptedSecretStore::set_raw_ciphertext_for_test(
  self : WebEncryptedSecretStore,
  key : String,
  raw : String,
) -> Unit {
  self.write_raw(self.storage_key(key), raw)
}

///|
pub fn WebEncryptedSecretStore::set(
  self : WebEncryptedSecretStore,
  key : String,
  value : String,
) -> Bool {
  if self.dek.length() != 32 {
    return false
  }
  let iv = js_web_get_random_values(12)
  let eff_iv = if iv.length() == 12 {
    iv
  } else if self.headless {
    @caps_crypto.bytes_slice(
      @caps_crypto.sha256_bytes(
        @utf8.encode(self.app_id + ":" + key + ":" + value),
      ),
      0,
      12,
    )
  } else {
    return false
  }
  let aad = @utf8.encode("\{self.app_id}:\{key}")
  let pt = @utf8.encode(value)
  let ct = @caps_crypto.aes_gcm_encrypt_pure(self.dek, eff_iv, pt, aad) catch {
    _ => return false
  }
  let payload = "enc:v1:" +
    @caps_crypto.bytes_to_hex(@caps_crypto.bytes_concat(eff_iv, ct))
  self.write_raw(self.storage_key(key), payload)
  true
}

///|
pub fn WebEncryptedSecretStore::get(
  self : WebEncryptedSecretStore,
  key : String,
) -> String? {
  if self.dek.length() != 32 {
    return None
  }
  let raw = match self.read_raw(self.storage_key(key)) {
    Some(s) => s
    None => return None
  }
  if !raw.has_prefix("enc:v1:") {
    // Never accept unauthenticated plaintext entries
    return None
  }
  let hex = raw[7:].to_owned()
  let blob = @caps_crypto.hex_to_bytes(hex) catch { _ => return None }
  if blob.length() < 28 {
    return None
  }
  let iv = @caps_crypto.bytes_slice(blob, 0, 12)
  let ct = @caps_crypto.bytes_slice(blob, 12, blob.length())
  let aad = @utf8.encode("\{self.app_id}:\{key}")
  let pt = @caps_crypto.aes_gcm_decrypt_pure(self.dek, iv, ct, aad) catch {
    _ => return None
  }
  Some(@utf8.decode_lossy(pt[:]))
}

///|
pub fn WebEncryptedSecretStore::delete(
  self : WebEncryptedSecretStore,
  key : String,
) -> Bool {
  self.delete_raw(self.storage_key(key))
}

// ---- WebAuthn / Passkeys & Biometrics ----

///|
extern "js" fn js_web_is_secure_webauthn() -> Bool =
  #| () => {
  #|   try {
  #|     return typeof window !== "undefined" &&
  #|       Boolean(window.isSecureContext) &&
  #|       typeof PublicKeyCredential === "function" &&
  #|       typeof navigator !== "undefined" &&
  #|       !!navigator.credentials;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_probe_uvpa_async(on_avail : (Bool) -> Unit) -> Unit =
  #| (onAvail) => {
  #|   try {
  #|     if (typeof PublicKeyCredential !== "function" || typeof PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable !== "function") {
  #|       onAvail(false);
  #|       return;
  #|     }
  #|     Promise.resolve(PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable())
  #|       .then((ok) => onAvail(Boolean(ok)))
  #|       .catch(() => onAvail(false));
  #|   } catch {
  #|     onAvail(false);
  #|   }
  #| }

///|
extern "js" fn js_web_passkey_ceremony(
  is_create : Bool,
  rp_id : String,
  challenge_b64url : String,
  user_id : String,
  user_name : String,
  on_ok : (String, String, Bytes, Bytes) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (isCreate, rpId, challengeB64Url, userId, userName, onOk, onErr) => {
  #|   (async () => {
  #|     try {
  #|       if (typeof PublicKeyCredential !== "function" || typeof navigator === "undefined" || !navigator.credentials) {
  #|         onErr("caps-web: WebAuthn PublicKeyCredential is unavailable in this context");
  #|         return;
  #|       }
  #|       const b64uToBytes = (s) => {
  #|         const pad = s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4);
  #|         const bin = atob(pad);
  #|         const out = new Uint8Array(bin.length);
  #|         for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  #|         return out;
  #|       };
  #|       const bytesToB64u = (u8) => {
  #|         let bin = "";
  #|         for (let i = 0; i < u8.length; i++) bin += String.fromCharCode(u8[i]);
  #|         return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  #|       };
  #|       const challenge = b64uToBytes(String(challengeB64Url));
  #|       const cred = isCreate
  #|         ? await navigator.credentials.create({
  #|             publicKey: {
  #|               rp: { id: String(rpId), name: String(rpId) },
  #|               user: {
  #|                 id: new TextEncoder().encode(String(userId || "user")),
  #|                 name: String(userName || "user"),
  #|                 displayName: String(userName || "user"),
  #|               },
  #|               challenge,
  #|               pubKeyCredParams: [{ type: "public-key", alg: -7 }, { type: "public-key", alg: -257 }],
  #|               authenticatorSelection: { authenticatorAttachment: "platform", userVerification: "required" },
  #|               timeout: 60000,
  #|             },
  #|           })
  #|         : await navigator.credentials.get({
  #|             publicKey: {
  #|               rpId: String(rpId),
  #|               challenge,
  #|               userVerification: "required",
  #|               timeout: 60000,
  #|             },
  #|           });
  #|       if (!cred || !cred.response) { onErr("WebAuthn ceremony returned null credential"); return; }
  #|       const credId = cred.rawId ? bytesToB64u(new Uint8Array(cred.rawId)) : String(cred.id || "");
  #|       const clientData = new TextDecoder().decode(new Uint8Array(cred.response.clientDataJSON));
  #|       const authData = cred.response.authenticatorData
  #|         ? new Uint8Array(cred.response.authenticatorData)
  #|         : (cred.response.attestationObject ? new Uint8Array(cred.response.attestationObject) : new Uint8Array(0));
  #|       const sig = cred.response.signature ? new Uint8Array(cred.response.signature) : new Uint8Array(0);
  #|       onOk(credId, clientData, authData, sig);
  #|     } catch (e) {
  #|       onErr(String(e && e.message ? e.message : e));
  #|     }
  #|   })();
  #| }

///|
extern "js" fn js_web_oauth_popup(
  auth_url : String,
  channel_name : String,
  on_cb : (Bool, String) -> Unit,
) -> Unit =
  #| (authUrl, channelName, onCb) => {
  #|   try {
  #|     if (typeof window === "undefined" || typeof window.open !== "function") {
  #|       onCb(false, "caps-web: OAuth popup requires a browser window");
  #|       return;
  #|     }
  #|     const popup = window.open(String(authUrl), "caps_oauth", "popup=yes,width=520,height=680");
  #|     if (!popup) {
  #|       onCb(false, "caps-web: OAuth popup was blocked by the browser");
  #|       return;
  #|     }
  #|     let done = false;
  #|     const finish = (ok, val) => {
  #|       if (done) return;
  #|       done = true;
  #|       try { window.removeEventListener("message", onMsg); } catch {}
  #|       try { if (bc) bc.close(); } catch {}
  #|       try { clearInterval(timer); } catch {}
  #|       onCb(ok, val);
  #|     };
  #|     const onMsg = (ev) => {
  #|       try {
  #|         if (ev && ev.origin === window.location.origin && ev.data && typeof ev.data.hostOAuthCallbackUrl === "string") {
  #|           finish(true, ev.data.hostOAuthCallbackUrl);
  #|         }
  #|       } catch {}
  #|     };
  #|     window.addEventListener("message", onMsg);
  #|     let bc = null;
  #|     if (typeof BroadcastChannel === "function") {
  #|       bc = new BroadcastChannel(String(channelName));
  #|       bc.onmessage = (ev) => {
  #|         if (ev && typeof ev.data === "string" && ev.data.length > 0) finish(true, ev.data);
  #|       };
  #|     }
  #|     const timer = setInterval(() => {
  #|       if (popup.closed) finish(false, "OAuth popup closed by user");
  #|     }, 400);
  #|   } catch (e) {
  #|     onCb(false, String(e && e.message ? e.message : e));
  #|   }
  #| }

///|
fn detect_web_biometric_kind() -> @caps_biometrics.BiometricKind {
  let ua = js_web_user_agent()
  if ua.contains("Windows") {
    WindowsHello
  } else if ua.contains("iPhone") ||
    ua.contains("iPad") ||
    ua.contains("Macintosh") {
    TouchId
  } else {
    Fingerprint
  }
}

///|
pub struct WebAuthnBiometricDriver {
  priv secrets : WebEncryptedSecretStore
  priv mut uvpa_probed : Bool
  priv mut uvpa_available : Bool
  priv mut verified_until_ms : Double
}

///|
pub fn WebAuthnBiometricDriver::new(
  secrets~ : WebEncryptedSecretStore,
) -> WebAuthnBiometricDriver {
  let drv : WebAuthnBiometricDriver = {
    secrets,
    uvpa_probed: false,
    uvpa_available: false,
    verified_until_ms: 0.0,
  }
  if js_web_is_secure_webauthn() {
    js_web_probe_uvpa_async(fn(ok) {
      drv.uvpa_probed = true
      drv.uvpa_available = ok
    })
  }
  drv
}

///|
pub fn WebAuthnBiometricDriver::mark_webauthn_verified(
  self : WebAuthnBiometricDriver,
  ttl_ms~ : Double = 60000.0,
) -> Unit {
  self.verified_until_ms = js_web_date_now_ms() + ttl_ms
}

///|
fn WebAuthnBiometricDriver::has_fresh_verification(
  self : WebAuthnBiometricDriver,
) -> Bool {
  self.verified_until_ms > js_web_date_now_ms()
}

///|
pub impl @caps_biometrics.BiometricDriver for WebAuthnBiometricDriver with fn availability(
  self,
) {
  if !js_web_is_secure_webauthn() {
    return Unavailable(
      "caps-web: WebAuthn PublicKeyCredential requires a secure browser context (HTTPS/localhost)",
    )
  }
  if !self.uvpa_probed {
    NotEnrolled
  } else if self.uvpa_available {
    Available(detect_web_biometric_kind())
  } else {
    NotEnrolled
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for WebAuthnBiometricDriver with fn authenticate(
  self,
  _reason,
) {
  if !js_web_is_secure_webauthn() {
    return Failed(
      "caps-web: WebAuthn PublicKeyCredential requires a secure browser context (HTTPS/localhost)",
    )
  }
  if self.has_fresh_verification() {
    Authenticated
  } else {
    Failed(
      "caps-web: WebAuthn authentication is asynchronous; complete AuthHost::authenticate_passkey first",
    )
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for WebAuthnBiometricDriver with fn put_protected_secret(
  self,
  key,
  value,
  _policy,
) {
  if self.secrets.set("bio:" + key, value) {
    Ok(())
  } else {
    Err("caps-web: encrypted secret store unavailable")
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for WebAuthnBiometricDriver with fn get_protected_secret(
  self,
  key,
  reason,
) {
  if !js_web_is_secure_webauthn() {
    return Unavailable(
      "caps-web: WebAuthn protected secrets require a secure browser context",
    )
  }
  match @caps_biometrics.BiometricDriver::authenticate(self, reason) {
    Authenticated =>
      match self.secrets.get("bio:" + key) {
        Some(v) => Value(v)
        None => NotFound
      }
    Cancelled => AuthCancelled
    Failed(msg) => AuthFailed(msg)
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for WebAuthnBiometricDriver with fn delete_protected_secret(
  self,
  key,
) {
  self.secrets.delete("bio:" + key)
}

///|
pub struct WebAuthDriver {
  priv app_id : String
  priv bio : WebAuthnBiometricDriver
  priv on_wake : () -> Unit
}

///|
pub fn WebAuthDriver::new(
  app_id~ : String,
  bio~ : WebAuthnBiometricDriver,
  on_wake~ : () -> Unit = fn() { () },
) -> WebAuthDriver {
  { app_id, bio, on_wake, }
}

///|
pub impl @caps_auth.AuthDriver for WebAuthDriver with fn is_supported(_self) {
  js_web_is_secure_webauthn() || js_has_window_open()
}

///|
pub impl @caps_auth.AuthDriver for WebAuthDriver with fn start_oauth_session(
  self,
  spec,
  cb,
) {
  js_web_oauth_popup(spec.auth_url, "app:oauth:" + self.app_id, fn(ok, val) {
    if ok {
      cb(Ok(val))
    } else {
      cb(Err(val))
    }
    (self.on_wake)()
  })
}

///|
pub impl @caps_auth.AuthDriver for WebAuthDriver with fn sign_in_with_apple(
  _self,
  _req,
  cb,
) {
  cb(
    Err(
      "caps-web: native Sign in with Apple requires ASAuthorizationController; use OAuth session on web",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for WebAuthDriver with fn apple_credential_state(
  _self,
  _user_id,
  cb,
) {
  cb(@caps_auth.AppleCredentialState::NotFound)
}

///|
pub impl @caps_auth.AuthDriver for WebAuthDriver with fn create_passkey(
  self,
  challenge,
  cb,
) {
  js_web_passkey_ceremony(
    true,
    challenge.rp_id,
    challenge.challenge_b64url,
    challenge.user_id.unwrap_or("user"),
    challenge.user_name.unwrap_or("user"),
    fn(cred_id, client_data_json, auth_data, sig) {
      self.bio.mark_webauthn_verified()
      cb(
        Ok({
          credential_id: cred_id,
          rp_id: challenge.rp_id,
          client_data_json,
          authenticator_data: auth_data,
          signature: sig,
        }),
      )
      (self.on_wake)()
    },
    fn(err) {
      cb(Err(err))
      (self.on_wake)()
    },
  )
}

///|
pub impl @caps_auth.AuthDriver for WebAuthDriver with fn authenticate_passkey(
  self,
  challenge,
  cb,
) {
  js_web_passkey_ceremony(
    false,
    challenge.rp_id,
    challenge.challenge_b64url,
    challenge.user_id.unwrap_or(""),
    challenge.user_name.unwrap_or(""),
    fn(cred_id, client_data_json, auth_data, sig) {
      self.bio.mark_webauthn_verified()
      cb(
        Ok({
          credential_id: cred_id,
          rp_id: challenge.rp_id,
          client_data_json,
          authenticator_data: auth_data,
          signature: sig,
        }),
      )
      (self.on_wake)()
    },
    fn(err) {
      cb(Err(err))
      (self.on_wake)()
    },
  )
}
