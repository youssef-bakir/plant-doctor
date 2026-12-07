# Front-end rules

- Use plain HTML, CSS, and JavaScript only. Do not use a CDN or frontend framework.
- Use bundled local fonts: Cairo for Arabic and Inter for Latin text.
- Keep code readable and student-friendly, with short comments for non-obvious behavior.
- Put all user-facing UI text in `web/i18n/ar.json` and `web/i18n/en.json`; keep their keys identical.
- Keep technical numbers and diagnostics hidden unless the URL has `?dev=1`.
- Use small corner radii (6–10px), thin borders, and restrained shadows.
- Port 8000 may be occupied by a stale server; start development servers on a free port.
- Do not change AI logic, thresholds, safety gates, API behavior, or database logic during UI work.
