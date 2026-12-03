/* ==========================================================================
   DNA — PARAMETRIC DOUBLE HELIX
   --------------------------------------------------------------------------
   A DNA double helix in the same visual language as the Leishmania model: a
   cloud of particles that the WebGL renderer turns into lit, instanced
   geometry.

   WHY IT SHARES THE LEISHMANIA PIPELINE
   The renderer consumes a simple contract — a list of particles, each with a
   position, a hue index, a size and a `part` tag — so anything that produces
   that list renders identically. Keeping the two models separate (rather than
   bolting DNA onto the parasite's builder) means neither can break the other,
   while both still get the same lighting, palette and camera.

   GEOMETRY
   The classic B-DNA form: two antiparallel sugar-phosphate backbones wound
   into a right-handed helix, with base pairs bridging them.

     · 10.5 base pairs per turn
     · 3.4 Å rise per base pair, so one turn is ~36 Å
     · 20 Å diameter
     · a major and a minor groove, which is what the two backbones' offset
       produces and what most naive helices get wrong

   The grooves are the detail that makes a helix read as DNA rather than as a
   spring: the two backbones are NOT diametrically opposite. Offsetting the
   second strand by about 140° rather than 180° creates the asymmetric
   grooves.

   Coordinates: the helix axis is +Z. Units are arbitrary but consistent, so
   the renderer's camera fitting works unchanged.
   ========================================================================== */
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.DnaModel = api;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  var DEFAULTS = {
    count: 34000,

    // Helix geometry, in the same arbitrary units the parasite uses.
    turns: 3.6,          // how many full turns to draw. Fewer turns
                         // read as a molecule; more read as a spring.
    rise: 0.42,          // distance along the axis per BASE PAIR
    bpPerTurn: 10.5,     // B-DNA
    radius: 0.95,        // backbone radius (20 Å diameter / 2, scaled)
    strandOffset: 140,   // degrees between the two backbones -> creates the
                         // major and minor grooves. 180 would make a ladder.

    // Particle budget, as fractions of the total.
    backboneShare: 0.46,
    baseShare: 0.34,
    rungShare: 0.12,
    ambientShare: 0.08,

    // Thickness of each drawn element, as a fraction of the helix radius.
    backboneThick: 0.26,
    baseThick: 0.085,

    // How much of the interior to fill. DNA is a surface object: almost all
    // particles belong on the strands, with very few inside.
    shellBias: 0.90,

    // Colour weighting, matching the parasite's palette roles.
    hueIris: 0.30,
    hueVerdant: 0.34,
    hueAmber: 0.10,

    seed: 7
  };

  /* Deterministic RNG, so a preset always reproduces. */
  function makeRng(seed) {
    var s = (seed >>> 0) || 1;
    return function () {
      s ^= s << 13; s >>>= 0;
      s ^= s >> 17;
      s ^= s << 5;  s >>>= 0;
      return s / 4294967296;
    };
  }

  /* ======================================================================
     build(opts) -> { particles, meta, palette }
     ====================================================================== */
  function build(options) {
    var o = {}, k;
    for (k in DEFAULTS) if (DEFAULTS.hasOwnProperty(k)) o[k] = DEFAULTS[k];
    if (options) for (k in options) if (options.hasOwnProperty(k)) o[k] = options[k];

    var rnd = makeRng(o.seed);
    var pts = [];
    var i, u, th, sq;

    var bp = Math.max(2, Math.round(o.turns * o.bpPerTurn));  // total base pairs
    var totalLen = bp * o.rise;                               // helix length
    var twistPerBp = (Math.PI * 2) / o.bpPerTurn;             // radians per bp
    var off = (o.strandOffset * Math.PI) / 180;               // strand 2 offset

    /* ---- Backbones ------------------------------------------------------
       Two strands running the length of the axis, each a helical ribbon. */
    var nBack = Math.floor(o.count * o.backboneShare);
    for (i = 0; i < nBack; i++) {
      // Which strand, and where along it.
      var strand = i % 2;
      var f = rnd();
      var bpIndex = f * bp;
      var angle = bpIndex * twistPerBp + (strand ? off : 0);
      var z = bpIndex * o.rise - totalLen / 2;

      // A ribbon, not a line: give each backbone particle a small tube radius.
      var tube = o.backboneThick * o.radius;
      th = rnd() * Math.PI * 2;
      var tr = Math.sqrt(rnd()) * tube;

      var r = o.radius + Math.cos(th) * tr;
      var a = angle + (Math.sin(th) * tr) / o.radius;

      pts.push({
        x: Math.cos(a) * r,
        y: Math.sin(a) * r,
        z: z,
        part: 'strand',
        hue: strand ? 1 : 0,          // the two backbones differ in colour
        fixed: true,
        size: 0.75 + rnd() * 0.6,
        t: f
      });
    }

    /* ---- Base pairs -----------------------------------------------------
       A rung bridging the two backbones at each base pair. Drawn as a short
       line from one strand to the other, with a slight thinning in the middle
       where the two bases meet. */
    var nBase = Math.floor(o.count * o.baseShare);
    for (i = 0; i < nBase; i++) {
      var bf = rnd();
      var bpi = Math.floor(bf * bp);
      var bz = bpi * o.rise - totalLen / 2;
      var ang1 = bpi * twistPerBp;

      // Position along the rung: 0 at strand 1, 1 at strand 2.
      var s = rnd();
      var a1 = ang1;
      var a2 = ang1 + off;
      var aa = a1 + (a2 - a1) * s;
      // Radius dips slightly toward the axis at the midpoint, which reads as
      // the two bases meeting rather than a straight rod.
      var rr = o.radius * (0.62 + 0.38 * Math.abs(Math.cos((s - 0.5) * Math.PI)));

      th = rnd() * Math.PI * 2;
      var tt = o.baseThick * o.radius;
      var br = Math.sqrt(rnd()) * tt;

      pts.push({
        x: Math.cos(aa) * rr + Math.cos(th) * br,
        y: Math.sin(aa) * rr + Math.sin(th) * br,
        z: bz + (rnd() - 0.5) * o.rise * 0.35,
        part: 'base',
        hue: 2,
        fixed: true,
        size: 0.60 + rnd() * 0.5,
        t: bf
      });
    }

    /* ---- Rungs ----------------------------------------------------------
       A denser core along the helix axis, so the structure reads as solid
       when seen end-on rather than as two hollow tubes. */
    var nRung = Math.floor(o.count * o.rungShare);
    for (i = 0; i < nRung; i++) {
      var rf = rnd();
      var rpi = Math.floor(rf * bp);
      var rz = rpi * o.rise - totalLen / 2;
      var rang = rpi * twistPerBp;

      var rr2 = o.radius * (0.15 + 0.5 * rnd());
      var ra = rang + (rnd() - 0.5) * 0.6;

      pts.push({
        x: Math.cos(ra) * rr2,
        y: Math.sin(ra) * rr2,
        z: rz + (rnd() - 0.5) * o.rise * 0.6,
        part: 'rung',
        hue: 3,
        fixed: true,
        size: 0.50 + rnd() * 0.4,
        t: rf
      });
    }

    /* ---- Ambient -------------------------------------------------------
       A little dust so the helix sits in a field rather than a void, matching
       the parasite. */
    var nAmb = Math.floor(o.count * o.ambientShare);
    var ambR = o.radius * 4.2;
    for (i = 0; i < nAmb; i++) {
      u  = rnd() * 2 - 1;
      th = rnd() * Math.PI * 2;
      sq = Math.sqrt(Math.max(0, 1 - u * u));
      var ar = ambR * (0.5 + Math.pow(rnd(), 0.6) * 0.8);
      pts.push({
        x: sq * Math.cos(th) * ar,
        y: sq * Math.sin(th) * ar,
        z: u * totalLen * 0.75,
        part: 'ambient',
        hue: 3 + Math.floor(rnd() * 4),
        fixed: true,
        size: 0.45 + rnd() * 0.45
      });
    }

    /* ---- Stable indices ------------------------------------------------
       One model, so every particle is its own morph target. Kept for the same
       reason as the parasite's: the renderer pairs index i with index i. */
    for (i = 0; i < pts.length; i++) pts[i].idx = i;

    /* ---- Body hues ------------------------------------------------------ */
    for (i = 0; i < pts.length; i++) {
      var p = pts[i];
      if (p.fixed) continue;
      var v = rnd();
      if (v < o.hueIris)                                     p.hue = 0;
      else if (v < o.hueIris + o.hueVerdant)                 p.hue = 1;
      else if (v < o.hueIris + o.hueVerdant + o.hueAmber)    p.hue = 2;
      else p.hue = 3 + Math.floor(rnd() * 4);
    }

    var share = {};
    for (i = 0; i < pts.length; i++) {
      share[pts[i].part] = (share[pts[i].part] || 0) + 1;
    }

    var zs = pts.map(function (q) { return q.z; });

    return {
      particles: pts,
      meta: {
        total: pts.length,
        share: share,
        zMin: Math.min.apply(null, zs),
        zMax: Math.max.apply(null, zs),
        options: o,
        basePairs: bp,
        turns: o.turns,
        radius: o.radius,
        // The renderer's camera fitting reads meta.ratio and meta.options.
        ratio: totalLen / (o.radius * 2),
        stage: 'dna'
      }
    };
  }

  /* The renderer takes particle tags and turns them into indices. These are
     DNA's categories; the parasite has its own, which is why the map is
     supplied by the model rather than fixed in the renderer. */
  var PART_MAP = { strand: 0, base: 1, rung: 2, ambient: 3 };

  /* DNA has no flagellum and no membrane, so the renderer must not try to
     beat or ripple it. Exported with the model so a caller cannot forget. */
  var MOTION = { hasFlagellum: false, hasMembrane: false };

  return {
    build: build,
    DEFAULTS: DEFAULTS,
    PART_MAP: PART_MAP,
    MOTION: MOTION
  };
});
