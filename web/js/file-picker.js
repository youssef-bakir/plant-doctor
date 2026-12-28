/* What it does: One small, translated file picker for forms, photos, and chat. */
(function () {
  const maxBytes = 8 * 1024 * 1024;
  function makeIcon(pathData) {
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("viewBox", "0 0 24 24"); svg.setAttribute("aria-hidden", "true");
    const path = document.createElementNS("http://www.w3.org/2000/svg", "path");
    path.setAttribute("d", pathData); path.setAttribute("fill", "none"); path.setAttribute("stroke", "currentColor"); path.setAttribute("stroke-width", "1.8"); path.setAttribute("stroke-linecap", "round"); path.setAttribute("stroke-linejoin", "round"); svg.append(path); return svg;
  }

  function text(key) { return (window.PD && PD.state.strings[key]) || key; }
  function formatSize(size) { return size < 1024 * 1024 ? Math.max(1, Math.round(size / 1024)) + " KB" : (size / 1024 / 1024).toFixed(1) + " MB"; }
  function initPicker(host) {
    const id = host.dataset.inputId;
    const kind = host.dataset.filePicker;
    const input = document.createElement("input");
    input.type = "file"; input.id = id; input.accept = "image/*";
    input.multiple = kind === "chat";
    input.className = "file-picker-input";
    input.dataset.i18nAriaLabel = host.dataset.titleKey;
    input.setAttribute("aria-label", text(host.dataset.titleKey));
    let validFiles = [];
    const area = document.createElement("div"); area.className = "file-picker-area";
    if (kind === "chat") {
      const button = document.createElement("button"); button.type = "button"; button.className = "file-picker-attach";
      button.append(makeIcon("m8 12.5 6.7-6.7a4 4 0 0 1 5.7 5.7l-8.6 8.6a6 6 0 0 1-8.5-8.5l8.6-8.6"));
      button.dataset.i18nAriaLabel = host.dataset.titleKey; button.setAttribute("aria-label", text(host.dataset.titleKey)); button.addEventListener("click", () => input.click());
      const previews = document.createElement("div"); previews.className = "file-picker-previews"; previews.setAttribute("aria-live", "polite");
      const alert = document.createElement("span"); alert.className = "file-picker-chat-error hidden"; alert.setAttribute("role", "alert");
      area.append(button, previews, alert);
    } else {
      area.classList.add("file-picker-card");
      if (kind === "avatar") area.classList.add("file-picker-avatar");
      const title = document.createElement("strong"); title.dataset.i18n = host.dataset.titleKey;
      const hint = document.createElement("span"); hint.dataset.i18n = host.dataset.hintKey;
      const choose = document.createElement("button"); choose.type = "button"; choose.className = "btn btn-secondary file-picker-choose"; choose.dataset.i18n = kind === "avatar" ? "avatar_change" : "file_choose";
      choose.addEventListener("click", () => input.click());
      const details = document.createElement("div"); details.className = "file-picker-details";
      const iconEl = document.createElement("span"); iconEl.className = "file-picker-icon"; iconEl.append(makeIcon("M12 16V4m0 0L7 9m5-5 5 5M4 15v4a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-4"));
      const preview = document.createElement("img"); preview.className = "file-picker-thumb hidden"; preview.alt = "";
      const avatarFallback = document.createElement("span"); avatarFallback.className = "avatar-fallback hidden"; avatarFallback.setAttribute("aria-hidden", "true"); avatarFallback.append(makeIcon("M12 20V9m0 4c4-1 7-4 8-8-4 1-7 4-8 8zm0 2c-4-1-6-3-7-7 3 1 6 3 7 7z"));
      const meta = document.createElement("div"); meta.className = "file-picker-meta";
      const name = document.createElement("strong"); name.className = "file-picker-name";
      const size = document.createElement("span"); size.className = "file-picker-size";
      meta.append(name, size); details.append(iconEl, avatarFallback, preview, meta);
      const actions = document.createElement("div"); actions.className = "file-picker-actions";
      const replace = document.createElement("button"); replace.type = "button"; replace.className = "btn btn-secondary"; replace.dataset.i18n = "file_replace"; replace.addEventListener("click", () => input.click());
      const remove = document.createElement("button"); remove.type = "button"; remove.className = "btn btn-secondary"; remove.dataset.i18n = "file_remove"; remove.addEventListener("click", () => { input.value = ""; validFiles = []; reset(); });
      actions.append(replace, remove);
      const error = document.createElement("p"); error.className = "file-picker-error hidden"; error.setAttribute("role", "alert");
      area.append(iconEl, title, hint, choose, details, actions, error);
      function reset() { details.classList.add("hidden"); actions.classList.add("hidden"); error.classList.add("hidden"); preview.classList.add("hidden"); preview.removeAttribute("src"); area.classList.remove("has-file"); if (kind === "avatar") { details.classList.remove("hidden"); avatarFallback.classList.remove("hidden"); } }
      host._reset = reset; host._card = { details, actions, error, preview, name, size };
      if (kind === "avatar") { details.classList.remove("hidden"); avatarFallback.classList.remove("hidden"); }
    }
    host.append(input, area);
    function render() {
      if (kind === "chat") {
        const previews = area.querySelector(".file-picker-previews"); previews.replaceChildren();
        Array.from(input.files || []).slice(0, 3).forEach((file, index) => {
          const item = document.createElement("span"); item.className = "file-picker-chat-thumb";
          const img = document.createElement("img"); img.src = URL.createObjectURL(file); img.alt = file.name;
          const remove = document.createElement("button"); remove.type = "button"; remove.className = "file-picker-remove"; remove.dataset.i18nAriaLabel = "file_remove"; remove.append(makeIcon("m6 6 12 12M18 6 6 18")); remove.setAttribute("aria-label", text("file_remove"));
          remove.addEventListener("click", () => { validFiles.splice(index, 1); setFiles(input, validFiles); render(); });
          item.append(img, remove); previews.append(item);
        });
      } else {
        const file = input.files && input.files[0];
        if (!file) { host._reset(); return; }
        const card = host._card; card.details.classList.remove("hidden"); card.actions.classList.remove("hidden"); card.name.textContent = file.name; card.size.textContent = formatSize(file.size); area.classList.add("has-file");
        card.preview.src = URL.createObjectURL(file); card.preview.classList.remove("hidden");
        if (kind === "avatar") area.querySelector(".avatar-fallback").classList.add("hidden");
      }
    }
    input.addEventListener("change", () => {
      const files = Array.from(input.files || []);
      const error = files.length > 3 ? "err_too_many_images" : files.some((f) => !f.type.startsWith("image/")) ? "file_error_type" : files.some((f) => f.size > maxBytes) ? "file_error_size" : "";
      if (error) { setFiles(input, validFiles); render(); if (host._card) { host._card.error.textContent = text(error); host._card.error.classList.remove("hidden"); } else { const alert = area.querySelector(".file-picker-chat-error"); alert.textContent = text(error); alert.classList.remove("hidden"); } return; }
      if (kind === "chat" && files.length > 3) return;
      validFiles = files;
      if (host._card) host._card.error.classList.add("hidden");
      render();
    });
    area.addEventListener("dragover", (event) => { event.preventDefault(); area.classList.add("is-dragging"); });
    area.addEventListener("dragleave", () => area.classList.remove("is-dragging"));
    area.addEventListener("drop", (event) => { event.preventDefault(); area.classList.remove("is-dragging"); setFiles(input, Array.from(event.dataTransfer.files).slice(0, kind === "chat" ? 3 : 1)); input.dispatchEvent(new Event("change")); });
  }
  function setFiles(input, files) { const data = new DataTransfer(); files.forEach((file) => data.items.add(file)); input.files = data.files; }
  const _initAllPickers = () => document.querySelectorAll("[data-file-picker]").forEach(initPicker);
  if (window.PD && PD.onReady) PD.onReady(_initAllPickers); else document.addEventListener("DOMContentLoaded", _initAllPickers);
  window.PDFilePicker = {
    sync(input) { input.dispatchEvent(new Event("change")); },
    showError(input, key) { const alert = input.closest(".shared-file-picker").querySelector(".file-picker-chat-error"); alert.textContent = text(key); alert.classList.remove("hidden"); },
    clearError(input) { const alert = input.closest(".shared-file-picker").querySelector(".file-picker-chat-error"); alert.classList.add("hidden"); },
    setAvatar(src) { const host = document.querySelector('[data-file-picker="avatar"]'); if (!host || !src) return; const card = host._card; card.preview.src = src; card.preview.classList.remove("hidden"); host.querySelector(".avatar-fallback").classList.add("hidden"); card.details.classList.remove("hidden"); card.name.dataset.i18n = "profile_photo"; card.size.textContent = ""; host.querySelector(".file-picker-area").classList.add("has-file"); }
  };
})();
