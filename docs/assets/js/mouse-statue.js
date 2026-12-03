/* ==========================================================================
   Mouse2Human â€” marble mouse
   A solid, smooth-shaded sculpture built from three.js primitives.
   White marble, slow turntable, drag to rotate.
   ========================================================================== */
import * as THREE from '../../dna-3d/vendor/three.module.min.js';

(function () {
  'use strict';

  var canvas = document.querySelector('.hero-stage canvas[data-mouse]');
  if (!canvas) return;

  var stage = canvas.parentElement;
  var heroImg = document.querySelector('.hero-marble');
  if (heroImg && heroImg.complete && heroImg.naturalWidth) return;
  var reduced = window.matchMedia &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  var renderer;
  try {
    renderer = new THREE.WebGLRenderer({ canvas: canvas, antialias: true, alpha: true });
  } catch (e) {
    return;
  }
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;

  var scene = new THREE.Scene();
  var camera = new THREE.PerspectiveCamera(30, 1, 0.1, 50);
  camera.position.set(0.1, 1.35, 5.6);
  camera.lookAt(0, 0.78, 0);

  /* ---- lights ----------------------------------------------------------- */
  scene.add(new THREE.AmbientLight(0xffffff, 0.38));

  var key = new THREE.DirectionalLight(0xfff6e8, 2.4);
  key.position.set(3.2, 5.2, 4.0);
  scene.add(key);

  var fill = new THREE.DirectionalLight(0xdfe8ff, 0.75);
  fill.position.set(-4.0, 2.2, 2.6);
  scene.add(fill);

  var rim = new THREE.DirectionalLight(0xffffff, 1.6);
  rim.position.set(-1.5, 3.2, -4.2);
  scene.add(rim);

  /* ---- marble ----------------------------------------------------------- */
  var marble = new THREE.MeshStandardMaterial({
    color: 0xf4f1e9,
    roughness: 0.48,
    metalness: 0.0
  });
  var marbleShade = new THREE.MeshStandardMaterial({
    color: 0xe4dfd2,
    roughness: 0.55,
    metalness: 0.0
  });
  var dark = new THREE.MeshStandardMaterial({
    color: 0x2a2721,
    roughness: 0.35,
    metalness: 0.0
  });

  var mouse = new THREE.Group();
  mouse.rotation.y = -0.28;
  scene.add(mouse);

  function ellipsoid(parent, x, y, z, sx, sy, sz, mat) {
    var m = new THREE.Mesh(new THREE.SphereGeometry(1, 40, 28), mat || marble);
    m.position.set(x, y, z);
    m.scale.set(sx, sy, sz);
    parent.add(m);
    return m;
  }

  /* body: haunch, barrel, chest â€” overlapping so the union reads smooth */
  ellipsoid(mouse, 0.46, 0.50, 0.00, 0.46, 0.44, 0.40, marble);      // haunch
  ellipsoid(mouse, 0.10, 0.62, 0.00, 0.60, 0.53, 0.47, marble);      // barrel
  ellipsoid(mouse, -0.28, 0.72, 0.00, 0.40, 0.40, 0.36, marble);     // chest

  /* head and snout â€” the reference sits with the nose tilted down */
  ellipsoid(mouse, -0.64, 0.97, 0.00, 0.34, 0.33, 0.30, marble);     // head
  ellipsoid(mouse, -0.89, 0.90, 0.00, 0.22, 0.17, 0.17, marble);     // muzzle
  ellipsoid(mouse, -1.03, 0.885, 0.00, 0.065, 0.055, 0.06, dark);    // nose

  /* ears: thin discs on the sides of the head */
  ellipsoid(mouse, -0.55, 1.24, -0.17, 0.135, 0.16, 0.045, marbleShade);
  ellipsoid(mouse, -0.55, 1.24, 0.17, 0.135, 0.16, 0.045, marbleShade);
  ellipsoid(mouse, -0.55, 1.22, -0.205, 0.085, 0.10, 0.02, marble);
  ellipsoid(mouse, -0.55, 1.22, 0.205, 0.085, 0.10, 0.02, marble);

  /* eyes */
  ellipsoid(mouse, -0.79, 1.02, -0.265, 0.042, 0.046, 0.035, dark);
  ellipsoid(mouse, -0.79, 1.02, 0.265, 0.042, 0.046, 0.035, dark);

  /* front paws, held together at the chest */
  ellipsoid(mouse, -0.58, 0.60, -0.10, 0.095, 0.16, 0.085, marble);
  ellipsoid(mouse, -0.58, 0.60, 0.10, 0.095, 0.16, 0.085, marble);

  /* hind feet */
  ellipsoid(mouse, 0.42, 0.075, -0.20, 0.24, 0.065, 0.10, marble);
  ellipsoid(mouse, 0.42, 0.075, 0.20, 0.24, 0.065, 0.10, marble);

  /* tail: a smooth curve resting to the right */
  var tailCurve = new THREE.CatmullRomCurve3([
    new THREE.Vector3(0.80, 0.30, 0.02),
    new THREE.Vector3(1.02, 0.16, 0.06),
    new THREE.Vector3(1.22, 0.075, 0.02),
    new THREE.Vector3(1.38, 0.055, -0.12),
    new THREE.Vector3(1.30, 0.045, -0.30)
  ]);
  var tail = new THREE.Mesh(new THREE.TubeGeometry(tailCurve, 80, 0.032, 10, false), marbleShade);
  mouse.add(tail);

  /* soft contact shadow, painted on a canvas so it needs no shadow maps */
  (function addShadow() {
    var c = document.createElement('canvas');
    c.width = c.height = 256;
    var g = c.getContext('2d');
    var grad = g.createRadialGradient(128, 128, 8, 128, 128, 124);
    grad.addColorStop(0, 'rgba(0,0,0,0.55)');
    grad.addColorStop(0.55, 'rgba(0,0,0,0.22)');
    grad.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = grad;
    g.fillRect(0, 0, 256, 256);
    var tex = new THREE.CanvasTexture(c);
    tex.colorSpace = THREE.SRGBColorSpace;
    var mat = new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false });
    var plane = new THREE.Mesh(new THREE.PlaneGeometry(2.6, 1.7), mat);
    plane.rotation.x = -Math.PI / 2;
    plane.position.set(0.25, 0.01, 0);
    scene.add(plane);
  })();

  /* ---- resize ----------------------------------------------------------- */
  function resize() {
    var w = stage.clientWidth || 560;
    var h = stage.clientHeight || 440;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }
  resize();
  window.addEventListener('resize', resize);

  /* ---- interaction ------------------------------------------------------ */
  var targetY = mouse.rotation.y;
  var targetX = 0;
  var dragging = false, lx = 0, ly = 0;

  canvas.style.touchAction = 'pan-y';
  canvas.style.cursor = 'grab';

  canvas.addEventListener('pointerdown', function (e) {
    dragging = true; lx = e.clientX; ly = e.clientY;
    canvas.style.cursor = 'grabbing';
    canvas.setPointerCapture(e.pointerId);
  });
  canvas.addEventListener('pointermove', function (e) {
    if (!dragging) return;
    targetY += (e.clientX - lx) * 0.01;
    targetX += (e.clientY - ly) * 0.004;
    targetX = Math.max(-0.35, Math.min(0.35, targetX));
    lx = e.clientX; ly = e.clientY;
  });
  ['pointerup', 'pointercancel', 'pointerleave'].forEach(function (evt) {
    canvas.addEventListener(evt, function () {
      dragging = false;
      canvas.style.cursor = 'grab';
    });
  });

  /* ---- loop ------------------------------------------------------------- */
  var visible = true;
  if ('IntersectionObserver' in window) {
    new IntersectionObserver(function (entries) {
      visible = entries[0].isIntersecting;
    }, { threshold: 0 }).observe(stage);
  }

  var clock = new THREE.Clock();
  var fallback = document.querySelector('.hero-fallback');
  var first = true;
  function frame() {
    requestAnimationFrame(frame);
    if (!visible || !canvas.offsetParent) return;
    var dt = Math.min(0.05, clock.getDelta());
    if (!reduced && !dragging) targetY += dt * 0.16;   // slow turntable
    mouse.rotation.y += (targetY - mouse.rotation.y) * 0.08;
    mouse.rotation.x += (targetX - mouse.rotation.x) * 0.08;
    renderer.render(scene, camera);
    if (first && fallback) { fallback.style.display = 'none'; first = false; }
  }
  frame();
})();

