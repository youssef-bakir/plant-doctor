/* What it does: Procedural Three.js Nile botanical hero with reduced-motion and tab-visibility guards. */
window.Hero3D = (function () {
  let renderer = null;
  let rafId = null;

  function buildLeafMesh(material) {
    const shape = new THREE.Shape();
    shape.moveTo(0, 0);
    shape.bezierCurveTo(0.42, 0.35, 0.48, 1.05, 0, 1.65);
    shape.bezierCurveTo(-0.48, 1.05, -0.42, 0.35, 0, 0);
    const geom = new THREE.ExtrudeGeometry(shape, { depth: 0.04, bevelEnabled: true, bevelSize: 0.015, bevelThickness: 0.015, bevelSegments: 2 });
    const mesh = new THREE.Mesh(geom, material);
    mesh.castShadow = false;
    return mesh;
  }

  function mount(stageId, fallbackId) {
    const stage = document.getElementById(stageId);
    const fallback = document.getElementById(fallbackId);
    if (!stage || typeof THREE === "undefined") return;

    const reduce = document.documentElement.getAttribute("data-reduce-motion") === "true"
      || (window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);
    if (reduce) return;

    try {
      const scene = new THREE.Scene();
      const w = stage.clientWidth || 420;
      const h = stage.clientHeight || 360;
      const camera = new THREE.PerspectiveCamera(42, w / h, 0.1, 50);
      camera.position.set(0, 1.1, 5.2);

      renderer = new THREE.WebGLRenderer({ alpha: true, antialias: true, powerPreference: "high-performance" });
      renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
      renderer.setSize(w, h);
      stage.appendChild(renderer.domElement);
      if (fallback) fallback.classList.add("hidden");

      const amb = new THREE.AmbientLight(0xf7f1e3, 0.75);
      const key = new THREE.DirectionalLight(0xf0b336, 1.25);
      key.position.set(3, 5, 4);
      const rim = new THREE.DirectionalLight(0x4bb57b, 0.85);
      rim.position.set(-4, 2, -3);
      scene.add(amb, key, rim);

      const plantGroup = new THREE.Group();
      scene.add(plantGroup);

      const stemMat = new THREE.MeshStandardMaterial({ color: 0x2f8c63, roughness: 0.5 });
      const stemGeom = new THREE.CylinderGeometry(0.05, 0.09, 2.2, 12);
      const stem = new THREE.Mesh(stemGeom, stemMat);
      stem.position.y = -0.35;
      plantGroup.add(stem);

      const leafMat = new THREE.MeshStandardMaterial({ color: 0x3ba676, roughness: 0.38, metalness: 0.08 });
      const goldMat = new THREE.MeshStandardMaterial({ color: 0xe09f1f, roughness: 0.35, metalness: 0.15 });
      const leaves = [];
      for (let i = 0; i < 6; i++) {
        const m = buildLeafMesh(i === 5 ? goldMat : leafMat);
        const angle = (i / 5) * Math.PI * 2;
        m.position.set(0, -0.5 + i * 0.28, 0);
        m.rotation.set(0.55 + (i % 2) * 0.2, angle, 0.25);
        m.scale.setScalar(0.55 + i * 0.06);
        plantGroup.add(m);
        leaves.push({ mesh: m, baseRx: m.rotation.x, baseRy: m.rotation.y, phase: i * 0.9 });
      }

      let mx = 0;
      let my = 0;
      stage.addEventListener("pointermove", (e) => {
        const r = stage.getBoundingClientRect();
        mx = ((e.clientX - r.left) / r.width - 0.5) * 0.6;
        my = ((e.clientY - r.top) / r.height - 0.5) * 0.4;
      });

      const onResize = () => {
        if (!renderer) return;
        const nw = stage.clientWidth || 360;
        const nh = stage.clientHeight || 320;
        camera.aspect = nw / nh;
        camera.updateProjectionMatrix();
        renderer.setSize(nw, nh);
      };
      window.addEventListener("resize", onResize);

      let t0 = performance.now();
      const tick = (now) => {
        if (!renderer) return;
        if (!document.hidden) {
          const dt = (now - t0) * 0.001;
          const scrollShift = Math.min(window.scrollY * 0.0012, 0.45);
          plantGroup.rotation.y = dt * 0.24 + mx;
          plantGroup.rotation.x = my + scrollShift * 0.3;
          plantGroup.position.y = Math.sin(dt * 1.1) * 0.08 - scrollShift * 0.4;
          leaves.forEach((lf) => {
            lf.mesh.rotation.x = lf.baseRx + Math.sin(dt * 1.4 + lf.phase) * 0.06;
          });
          renderer.render(scene, camera);
        }
        rafId = requestAnimationFrame(tick);
      };
      rafId = requestAnimationFrame(tick);

      window.addEventListener("pagehide", () => dispose());
    } catch (err) {
      if (fallback) fallback.classList.remove("hidden");
    }
  }

  function dispose() {
    if (rafId) cancelAnimationFrame(rafId);
    rafId = null;
    if (renderer) {
      renderer.dispose();
      renderer = null;
    }
  }

  return { mount, dispose };
})();
