(() => {
  "use strict";

  const API_BASE = (window.CHORUS_MOBILE_CONFIG && window.CHORUS_MOBILE_CONFIG.apiBase || "").replace(/\/$/, "");
  const DB_NAME = "chorus-mobile";
  const DB_VERSION = 1;
  const state = { screen: "login", accessToken: null, profile: null, mode: null, spaces: [], works: [], songs: [], files: [], space: null, work: null, songIndex: 0, activeFile: null, online: navigator.onLine };
  const $ = (id) => document.getElementById(id);
  let dbPromise;

  function openDb() {
    if (!("indexedDB" in window)) return Promise.reject(new Error("Este navegador no permite almacenamiento local."));
    if (!dbPromise) dbPromise = new Promise((resolve, reject) => {
      const req = indexedDB.open(DB_NAME, DB_VERSION);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains("metadata")) db.createObjectStore("metadata", { keyPath: "key" });
        if (!db.objectStoreNames.contains("files")) db.createObjectStore("files", { keyPath: "id" });
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
    return dbPromise;
  }

  async function dbRequest(store, mode, action) {
    const db = await openDb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(store, mode);
      const request = action(tx.objectStore(store));
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }

  const cacheMetadata = async (key, value) => dbRequest("metadata", "readwrite", s => s.put({ key, value, updatedAt: Date.now() }));
  const readMetadata = async key => (await dbRequest("metadata", "readonly", s => s.get(key)))?.value;
  const getCachedFile = async id => dbRequest("files", "readonly", s => s.get(id));

  async function api(path, options = {}, retry = true) {
    if (!state.online) throw new Error("No hay conexión. Puedes abrir el contenido que ya esté descargado.");
    const headers = new Headers(options.headers || {});
    headers.set("Accept", "application/json");
    if (state.accessToken) headers.set("Authorization", "Bearer " + state.accessToken);
    if (options.body && !(options.body instanceof FormData)) headers.set("Content-Type", "application/json");
    let response = await fetch(API_BASE + path, { ...options, credentials: "include", headers });
    if (response.status === 401 && retry && path !== "/api/v1/auth/refresh" && path !== "/api/v1/auth/login") {
      if (await refreshSession()) return api(path, options, false);
    }
    if (!response.ok) {
      let detail = "Error de comunicación con Chorus (" + response.status + ").";
      try { const body = await response.json(); detail = body.detail || detail; } catch (_) {}
      throw new Error(detail);
    }
    return response;
  }

  async function refreshSession() {
    try {
      const response = await fetch(API_BASE + "/api/v1/auth/refresh", { method: "POST", credentials: "include" });
      if (!response.ok) { state.accessToken = null; return false; }
      const data = await response.json();
      state.accessToken = data.access_token;
      if (!state.accessToken || (data.onboarding && data.onboarding.required)) { state.accessToken = null; return false; }
      return true;
    } catch (_) { state.accessToken = null; return false; }
  }

  async function authenticate() {
    if (!state.online || !await refreshSession()) { showScreen("login"); return; }
    try {
      const response = await api("/api/v1/auth/me", {}, false);
      state.profile = await response.json();
      showScreen("home");
    } catch (_) { state.accessToken = null; showScreen("login"); }
  }

  async function login(event) {
    event.preventDefault();
    const button = $("login-submit"); button.disabled = true; button.textContent = "Entrando…";
    $("login-message").textContent = "";
    try {
      const response = await fetch(API_BASE + "/api/v1/auth/login", {
        method: "POST", credentials: "include",
        headers: { "Content-Type": "application/json", "Accept": "application/json" },
        body: JSON.stringify({ email: $("login-email").value.trim(), password: $("login-password").value })
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.detail || "No se pudo iniciar sesión.");
      if (data.onboarding && data.onboarding.required) throw new Error("Tu cuenta necesita completar el alta antes de utilizar Chorus.");
      state.accessToken = data.access_token;
      const me = await api("/api/v1/auth/me", {}, false);
      state.profile = await me.json();
      $("login-password").value = "";
      showScreen("home");
    } catch (error) { $("login-message").textContent = error.message; }
    finally { button.disabled = false; button.textContent = "Entrar"; }
  }

  async function logout() {
    try { await fetch(API_BASE + "/api/v1/auth/logout", { method: "POST", credentials: "include", headers: state.accessToken ? { Authorization: "Bearer " + state.accessToken } : {} }); } catch (_) {}
    state.accessToken = null; state.profile = null; showScreen("login");
  }

  function showScreen(name) {
    document.querySelectorAll(".screen").forEach(el => el.classList.toggle("active", el.id === name + "-screen"));
    state.screen = name;
    document.querySelectorAll("[data-nav]").forEach(el => el.classList.toggle("active", el.dataset.nav === name));
    const nav = document.querySelector(".bottom-nav");
    nav.style.display = (name === "viewer" || name === "login") ? "none" : "";
  }

  function toast(message) {
    const el = $("toast"); el.textContent = message; el.classList.add("visible");
    clearTimeout(toast.timer); toast.timer = setTimeout(() => el.classList.remove("visible"), 2800);
  }

  function updateConnection() {
    state.online = navigator.onLine;
    const el = $("connection-state");
    el.className = "connection-state " + (state.online ? "online" : "offline");
    el.innerHTML = "<i></i>" + (state.online ? "Con conexión" : "Sin conexión");
    const offlineButton = $("offline-login");
    if (offlineButton) offlineButton.hidden = state.online;
    updateOfflineSummary();
  }

  async function updateOfflineSummary() {
    try {
      const entries = await readMetadata("downloaded-works") || [];
      $("offline-summary-text").textContent = entries.length ? entries.length + " trabajos guardados en este dispositivo." : "Consulta aquí los trabajos guardados en este dispositivo.";
    } catch (_) {}
  }

  function card(title, subtitle, icon, onClick, actionLabel = "Abrir") {
    const button = document.createElement("button"); button.type = "button"; button.className = "list-card";
    const glyph = document.createElement("span"); glyph.className = "list-card-icon"; glyph.textContent = icon;
    const main = document.createElement("span"); main.className = "list-card-main";
    const strong = document.createElement("strong"); strong.textContent = title || "Sin título";
    const small = document.createElement("small"); small.textContent = subtitle || "";
    main.append(strong, small);
    const arrow = document.createElement("span"); arrow.className = "list-card-arrow"; arrow.textContent = "›"; arrow.setAttribute("aria-label", actionLabel);
    button.append(glyph, main, arrow); button.addEventListener("click", onClick); return button;
  }

  function empty(container, message) {
    container.replaceChildren();
    const el = document.createElement("div"); el.className = "empty-state"; el.textContent = message; container.append(el);
  }

  async function openConcertMode() {
    state.mode = "concerts"; showScreen("spaces");
    const list = $("spaces-list"); list.innerHTML = '<div class="loading-state">Cargando espacios…</div>';
    $("spaces-message").textContent = "";
    try {
      const response = await api("/api/v1/spaces");
      state.spaces = await response.json();
      await cacheMetadata("spaces", state.spaces);
      renderSpaces();
    } catch (error) {
      const cached = await readMetadata("spaces").catch(() => []);
      state.spaces = cached || []; renderSpaces();
      $("spaces-message").textContent = state.spaces.length ? "Mostrando los espacios guardados. " + error.message : error.message;
    }
  }

  function renderSpaces() {
    const list = $("spaces-list"); list.replaceChildren();
    if (!state.spaces.length) return empty(list, "No hay espacios disponibles para esta cuenta.");
    state.spaces.forEach(space => list.append(card(space.name, space.space_type === "personal" ? "Espacio personal" : space.space_type === "project" ? "Proyecto" : "Grupo", space.space_type === "personal" ? "♙" : "♬", () => selectSpace(space))));
  }

  async function selectSpace(space) {
    state.space = space; $("selected-space-label").textContent = (space.name || "ESPACIO").toLocaleUpperCase("es");
    $("works-title").textContent = "Trabajos"; showScreen("works");
    const list = $("works-list"); list.innerHTML = '<div class="loading-state">Cargando trabajos…</div>'; $("works-message").textContent = "";
    try {
      const response = await api("/api/v1/spaces/" + encodeURIComponent(space.id) + "/preparation-works");
      state.works = await response.json();
      await cacheMetadata("works:" + space.id, state.works);
      renderWorks();
    } catch (error) {
      state.works = await readMetadata("works:" + space.id).catch(() => []) || [];
      renderWorks(); $("works-message").textContent = error.message;
    }
  }

  function renderWorks() {
    const list = $("works-list"); list.replaceChildren();
    if (!state.works.length) return empty(list, "Este espacio todavía no tiene trabajos de preparación.");
    state.works.forEach(work => list.append(card(work.title, [work.composer, work.event_name, work.event_date].filter(Boolean).join(" · ") || work.status || "Trabajo", "♫", () => selectWork(work))));
  }

  async function selectWork(work) {
    state.work = work; $("selected-work-title").textContent = work.title || "Canciones"; showScreen("songs");
    const list = $("songs-list"); list.innerHTML = '<div class="loading-state">Cargando canciones…</div>'; $("songs-message").textContent = "";
    try {
      const response = await api("/api/v1/spaces/" + encodeURIComponent(state.space.id) + "/preparation-works/" + encodeURIComponent(work.id) + "/items");
      state.songs = await response.json(); await cacheMetadata("items:" + work.id, state.songs); renderSongs();
    } catch (error) {
      state.songs = await readMetadata("items:" + work.id).catch(() => []) || [];
      renderSongs(); $("songs-message").textContent = error.message;
    }
  }

  function renderSongs() {
    const list = $("songs-list"); list.replaceChildren();
    if (!state.songs.length) return empty(list, "Este trabajo no contiene canciones todavía.");
    state.songs.forEach((song, index) => {
      const title = song.custom_title || song.title || song.work_title || song.work_id || "Obra musical";
      const subtitle = [song.composer, song.voice_label, song.instrument].filter(Boolean).join(" · ") || "Abrir materiales";
      list.append(card(title, subtitle, "♫", () => openSong(index)));
    });
  }

  async function openSong(index) {
    state.songIndex = index; const song = state.songs[index]; if (!song) return;
    $("viewer-work-title").textContent = state.work?.title || "Trabajo";
    $("viewer-song-title").textContent = song.custom_title || song.title || song.work_title || song.work_id || "Obra";
    $("viewer-position").textContent = (index + 1) + " / " + state.songs.length;
    showScreen("viewer"); $("viewer-content").innerHTML = '<div class="viewer-empty"><span>♫</span><p>Cargando archivos…</p></div>';
    $("file-switcher").replaceChildren(); state.files = [];
    // Los archivos del trabajo son materiales asociados al trabajo de preparación.
    try {
      const response = await api("/api/v1/spaces/" + encodeURIComponent(state.space.id) + "/preparation-works/" + encodeURIComponent(state.work.id) + "/files");
      state.files = await response.json(); await cacheMetadata("files:" + state.work.id, state.files);
    } catch (error) {
      state.files = await readMetadata("files:" + state.work.id).catch(() => []) || [];
      if (!state.files.length) { $("viewer-content").innerHTML = '<div class="viewer-empty"><span>♫</span><p>' + escapeHtml(error.message) + '</p></div>'; return; }
    }
    state.files = state.files.filter(file => file.resource_id && file.resource_id === song.resource_id);
    if (!state.files.length) {
      $("file-switcher").replaceChildren();
      $("viewer-content").innerHTML = '<div class="viewer-empty"><span>♫</span><p>El host todavía no facilita la relación entre los archivos y el Resource de esta canción.</p></div>';
      return;
    }
    renderFiles();
  }

  function escapeHtml(value) { return String(value).replace(/[&<>"']/g, c => ({ "&":"&amp;", "<":"&lt;", ">":"&gt;", '"':"&quot;", "'":"&#39;" }[c])); }

  function renderFiles() {
    const nav = $("file-switcher"); nav.replaceChildren();
    if (!state.files.length) { $("viewer-content").innerHTML = '<div class="viewer-empty"><span>♫</span><p>No hay archivos asociados a este trabajo.</p></div>'; return; }
    state.files.forEach((file, i) => {
      const button = document.createElement("button"); button.type = "button"; button.className = "file-chip"; button.textContent = file.display_name || file.filename || file.name || file.purpose || "Archivo " + (i + 1);
      button.addEventListener("click", () => openFile(file, button)); nav.append(button);
    });
    const preferred = state.files.find(f => f.purpose === "score") || state.files.find(f => f.purpose === "part") || state.files[0];
    openFile(preferred, nav.children[state.files.indexOf(preferred)]);
  }

  async function openFile(file, button) {
    state.activeFile = file;
    [...$("file-switcher").children].forEach(el => el.classList.toggle("active", el === button));
    const content = $("viewer-content"); content.replaceChildren();
    const id = file.file_id || file.id;
    let blobRecord = id ? await getCachedFile(id).catch(() => null) : null;
    let blob = blobRecord?.blob;
    if (!blob && state.online && id) {
      try {
        const response = await api("/api/v1/spaces/" + encodeURIComponent(state.space.id) + "/preparation-works/" + encodeURIComponent(state.work.id) + "/files/" + encodeURIComponent(id) + "/download");
        blob = await response.blob();
      } catch (error) { toast(error.message); }
    }
    if (!blob) { content.innerHTML = '<div class="viewer-empty"><span>↓</span><p>Este archivo no está descargado en el dispositivo.</p></div>'; return; }
    const url = URL.createObjectURL(blob);
    const mime = blob.type || file.mime_type || "";
    let element;
    if (mime.includes("pdf") || /\.pdf$/i.test(file.filename || file.name || "")) {
      element = document.createElement("iframe"); element.title = file.display_name || "Partitura PDF"; element.src = url;
    } else if (mime.startsWith("audio/") || file.purpose === "audio") {
      element = document.createElement("audio"); element.controls = true; element.src = url;
    } else if (mime.startsWith("video/") || file.purpose === "video") {
      element = document.createElement("video"); element.controls = true; element.playsInline = true; element.src = url;
    } else {
      content.innerHTML = '<div class="viewer-empty"><span>↗</span><p>Formato de archivo no reconocido por el visor.</p></div>'; return;
    }
    content.append(element);
  }

  async function showDownloads() {
    showScreen("downloads"); const list = $("downloads-list"); list.replaceChildren();
    const entries = await readMetadata("downloaded-works").catch(() => []) || [];
    if (!entries.length) empty(list, "Todavía no has guardado ningún trabajo en este dispositivo.");
    entries.forEach(entry => {
      const row = document.createElement("div"); row.className = "download-row";
      const title = document.createElement("strong"); title.textContent = entry.title;
      const meta = document.createElement("small"); meta.textContent = entry.fileCount + " archivos · " + new Date(entry.savedAt).toLocaleDateString("es-ES");
      const info = document.createElement("div"); info.append(title, meta);
      const remove = document.createElement("button"); remove.type = "button"; remove.textContent = "Quitar"; remove.addEventListener("click", () => removeDownload(entry));
      row.append(info, remove); list.append(row);
    });
    updateStorage();
  }

  async function updateStorage() {
    const files = await dbRequest("files", "readonly", s => s.getAll()).catch(() => []);
    const bytes = files.reduce((sum, item) => sum + (item.blob?.size || 0), 0);
    $("storage-used").textContent = formatBytes(bytes); $("storage-bar").style.width = Math.min(100, bytes / (500 * 1024 * 1024) * 100) + "%";
  }

  function formatBytes(n) { return n < 1024 * 1024 ? Math.round(n / 1024) + " KB" : (n / 1024 / 1024).toFixed(1) + " MB"; }

  async function removeDownload(entry) {
    const ids = entry.fileIds || [];
    for (const id of ids) await dbRequest("files", "readwrite", s => s.delete(id));
    const entries = (await readMetadata("downloaded-works") || []).filter(x => x.workId !== entry.workId);
    await cacheMetadata("downloaded-works", entries); showDownloads(); updateOfflineSummary();
  }

  async function downloadCurrentWork() {
    if (!state.online || !state.space || !state.work) return toast("Conéctate y abre un trabajo para descargarlo.");
    try {
      const response = await api("/api/v1/spaces/" + encodeURIComponent(state.space.id) + "/preparation-works/" + encodeURIComponent(state.work.id) + "/files");
      const files = await response.json(); const ids = [];
      for (const file of files) {
        const id = file.file_id || file.id; if (!id) continue;
        const download = await api("/api/v1/spaces/" + encodeURIComponent(state.space.id) + "/preparation-works/" + encodeURIComponent(state.work.id) + "/files/" + encodeURIComponent(id) + "/download");
        const blob = await download.blob();
        await dbRequest("files", "readwrite", s => s.put({ id, blob, workId: state.work.id, savedAt: Date.now() }));
        ids.push(id);
      }
      const entries = await readMetadata("downloaded-works") || [];
      const next = entries.filter(x => x.workId !== state.work.id);
      next.push({ workId: state.work.id, spaceId: state.space.id, title: state.work.title, fileIds: ids, fileCount: ids.length, savedAt: Date.now() });
      await cacheMetadata("downloaded-works", next); toast("Trabajo descargado en este dispositivo."); updateOfflineSummary();
    } catch (error) { toast(error.message); }
  }

  $("login-form").addEventListener("submit", login);
  $("offline-login").addEventListener("click", async () => {
    const spaces = await readMetadata("spaces").catch(() => []);
    if (!spaces || !spaces.length) { $("login-message").textContent = "No hay espacios guardados en este dispositivo."; return; }
    state.spaces = spaces;
    showScreen("home");
    toast("Modo sin conexión. Solo están disponibles los datos descargados.");
  });
  $("logout-button").addEventListener("click", logout);
  $("home-link").addEventListener("click", e => { e.preventDefault(); showScreen(state.accessToken ? "home" : "login"); });
  document.querySelectorAll("[data-mode]").forEach(button => button.addEventListener("click", () => {
    if (button.dataset.mode === "concerts") openConcertMode();
    else { state.mode = "scores"; toast("El acceso al catálogo OSAP se conectará en la siguiente fase de integración."); }
  }));
  document.querySelectorAll("[data-back]").forEach(button => button.addEventListener("click", () => {
    const target = button.dataset.back;
    if (target === "home") showScreen("home");
    else if (target === "spaces") openConcertMode();
    else if (target === "works") { if (state.space) selectSpace(state.space); }
    else if (target === "songs") { if (state.work) selectWork(state.work); }
  }));
  document.querySelectorAll("[data-nav]").forEach(button => button.addEventListener("click", () => button.dataset.nav === "downloads" ? showDownloads() : showScreen("home")));
  $("downloads-button").addEventListener("click", showDownloads);
  $("view-downloads").addEventListener("click", showDownloads);
  $("viewer-fullscreen").addEventListener("click", () => document.querySelector(".viewer-content").requestFullscreen?.());
  $("download-work").addEventListener("click", downloadCurrentWork);
  $("previous-song").addEventListener("click", () => { if (state.songIndex > 0) openSong(state.songIndex - 1); });
  $("next-song").addEventListener("click", () => { if (state.songIndex < state.songs.length - 1) openSong(state.songIndex + 1); });
  window.addEventListener("online", updateConnection); window.addEventListener("offline", updateConnection);
  window.addEventListener("beforeinstallprompt", event => { event.preventDefault(); window.deferredInstallPrompt = event; });
  if ("serviceWorker" in navigator && location.protocol !== "file:") navigator.serviceWorker.register("./sw.js").catch(() => {});
  updateConnection(); updateOfflineSummary();
  if (state.online) authenticate(); else showScreen("login");
  // Expose download action from the viewer toolbar only when the file APIs are verified.
  $("viewer-position").title = "Para descargar un trabajo, usa la opción correspondiente cuando esté disponible.";
})();
