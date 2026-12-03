/* ==========================================================================
   Mouse2Human â€” B-DNA double helix
   Loads the shared particle renderer and binds the home-page canvas.
   ========================================================================== */
(function () {
  'use strict';

  var DNA = {
    count: 16000,
    pointSize: 0.031,
    opacity: 1,
    emissive: 0.10,
    beatAmp: 0,
    beatFreq: 1.06,
    waveNum: 1.55,
    breathe: 0,
    autoRotate: 0.09,
    autoRotateAxis: 'z',
    paletteMode: 'mono',
    monoLift: 1,
    framing: 0.7,
    offsetX: 0,
    offsetY: 0,
    rotX: 0,
    rotY: 1.5708,
    showAmbient: false,
    hasFlagellum: false,
    hasMembrane: false,
    theme: 'light'
  };

  function reduced() {
    return window.matchMedia &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  }

  function bindDrag(canvas, inst) {
    var active = false, x = 0, y = 0;
    canvas.style.touchAction = 'pan-y';
    canvas.style.cursor = 'grab';

    canvas.addEventListener('pointerdown', function (e) {
      active = true; x = e.clientX; y = e.clientY;
      inst.dragging = true;
      canvas.style.cursor = 'grabbing';
      canvas.setPointerCapture(e.pointerId);
    });
    canvas.addEventListener('pointermove', function (e) {
      if (!active) return;
      inst.targetRot.y += (e.clientX - x) * 0.008;
      inst.targetRot.x += (e.clientY - y) * 0.005;
      x = e.clientX; y = e.clientY;
    });
    ['pointerup', 'pointercancel', 'pointerleave'].forEach(function (evt) {
      canvas.addEventListener(evt, function () {
        active = false; inst.dragging = false;
        canvas.style.cursor = 'grab';
      });
    });
  }

  function boot() {
    var canvas = document.querySelector('canvas[data-dna]');
    if (!canvas) return;

    import(new URL('dna-3d/webgl.js', document.baseURI).href).then(function (mod) {
      if (!mod.isSupported()) return;
      if (!window.DnaModel) return;
      var helix = new mod.LeishmaniaWebGL(canvas, Object.assign({}, DNA, {
        modelSource: window.DnaModel,
        autoRotate: reduced() ? 0 : DNA.autoRotate,
        framing: window.matchMedia('(max-width: 900px)').matches ? 0.37 : DNA.framing
      }));
      helix.start();
      bindDrag(canvas, helix);

      /* On phones the hero stacks: pin the helix to the mouse stage so it
         animates behind the sculpture instead of the whole column. */
      if (window.matchMedia('(max-width: 900px)').matches) {
        var hero = document.querySelector('.hero');
        var stage = document.querySelector('.hero-stage');

        var fit = function () {
          if (!hero || !stage) return;
          var hb = hero.getBoundingClientRect();
          var sb = stage.getBoundingClientRect();
          canvas.style.inset = 'auto';
          canvas.style.top = (sb.top - hb.top) + 'px';
          canvas.style.left = (sb.left - hb.left) + 'px';
          canvas.style.width = sb.width + 'px';
          canvas.style.height = sb.height + 'px';
          helix.resize();
        };

        fit();
        window.addEventListener('resize', fit);
        if (window.ResizeObserver && stage) {
          new ResizeObserver(fit).observe(stage);
        }
      }
    }).catch(function () {
      /* no WebGL: the stage keeps its fallback label */
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();









