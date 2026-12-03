/* ==========================================================================
   LEISHMANIA 3D — WEBGL RENDERER (Three.js)
   --------------------------------------------------------------------------
   Replaces the earlier Canvas 2D attempt, which was limited by its medium:
   flat 2D triangles, no lighting, and one draw call per particle. This uses
   the same approach the Dala reference uses (confirmed by inspecting their
   bundle: InstancedBufferGeometry + drawElementsInstanced + ShaderMaterial
   + a wireframe pass).

   SCALE CALIBRATION — the fix that mattered most
   The model's organism space has the body spanning z = +/-2.2 (a 2.2 : 1
   promastigote) and ambient dust out to ~7.5. An earlier version sized each
   particle in world units, so a "size 1.5" particle was almost as big as the
   cell and the whole thing rendered as a blob. Particle size is now a
   FRACTION of the organism's length, and the camera frames the actual bounds
   rather than a guessed distance.
   ========================================================================== */

import * as THREE from './vendor/three.module.min.js';

const PALETTE_HEX = [
  0x38b6ff, // 0 Accent          #38b6ff
  0x8cd6ff, // 1 Accent (light)  #8cd6ff — a tint, not a duplicate of slot 0
  0x15846e, // 2 Deep Verdant    #15846e
  0xc85aff, // 3 magenta
  0x5a96ff, // 4 blue
  0xff78b4, // 5 pink
  0x6edcd2  // 6 aqua
];

/* --------------------------------------------------------------------------
   Vertex shader.
   Animation happens per-instance on the GPU: the flagellar beat, the
   membrane breathing and the model orientation are all computed here.
   -------------------------------------------------------------------------- */
const VERT = /* glsl */`
  attribute vec3  iPos;    // position in stage A
  attribute vec3  iPos2;   // the SAME particle in stage B
  attribute vec3  iScat;   // unit random direction, for the dispersal
  attribute float iHue;
  attribute float iSize;   // fraction of organism length
  attribute float iPhase;  // 0..1 along the body / flagellum
  attribute float iPart;   // 0 body  1 flagellum  2 nucleus  3 kinetoplast  4 ambient

  uniform float uTime;
  uniform float uBeatAmp;
  uniform float uBeatFreq;
  uniform float uWaveNum;
  uniform float uBreathe;
  uniform float uSlope;
  uniform float uPointSize;   // base size, in organism units
  uniform float uOpacity;
  uniform float uScale;       // organism units -> world units
  uniform mat3  uRot;
  uniform float uMorph;      // 0 = stage A, 1 = stage B
  uniform float uScatter;    // 0 = intact, 1 = fully dispersed
  uniform float uScatterAmt; // how far particles fly, in organism units
  uniform float uHalfExtent;  // half the model's length along its axis
  uniform float uHasFlagellum;
  uniform float uHasMembrane;

  /* How large the organism is drawn, 0..1.
     ---------------------------------------------------------------------
     1 is its normal size; lower values shrink it toward its own centre, so
     raising it from 0 makes the model GROW OUTWARD FROM THE MIDDLE rather
     than sliding in from somewhere.

     Why this is separate from uScale: uScale maps the model's own units onto
     world units, and is fixed by the model's size so the camera fits it. This
     is an animation control on top of that, and it is applied to the POSITION
     only — not to the point size — so the particles themselves stay the same
     size while the shape opens out, which is what reads as growth rather than
     as a zoom. */
  uniform float uGrow;

  varying vec3  vNormal;
  varying float vHue;
  varying float vAlpha;

  const float TAU = 6.2831853;

  void main() {
    // --- Stage interpolation ----------------------------------------------
    // Both stages are generated with the same seed and the same generation
    // order, so particle i means the same piece of organism in each. Blending
    // position i against position i therefore reads as the cell
    // reorganising, not as unrelated points drifting.
    vec3 p = mix(iPos, iPos2, uMorph);

    // --- Dispersal --------------------------------------------------------
    // Each particle flees along its own fixed random direction, staggered by
    // its position so the break-up travels THROUGH the cell instead of the
    // whole cloud popping at once. The stagger is what makes it read as an
    // organism coming apart rather than as a glitch.
    if (uScatter > 0.001) {
      float stagger = 0.55 + 0.45 * sin(iPhase * 6.2831853 + iPos.z * 2.0);
      vec3 away = normalize(iScat + vec3(0.0, 0.0, 0.0001));
      p += away * uScatter * uScatterAmt * stagger;
      // A little outward push from the body axis, so the cloud blooms rather
      // than merely translating.
      p.xy *= 1.0 + uScatter * 0.55 * abs(iScat.x);
    }

    // --- Flagellar beat ---------------------------------------------------
    // A travelling wave along the whip's arc length. Two differences from a
    // naive version: the amplitude stays zero AT the attachment (a flagellum
    // is anchored, so it cannot move there), and it grows toward the tip. The
    // displacement is applied perpendicular to the local tangent, so the bend
    // travels down the filament instead of shearing it sideways.
    if (uHasFlagellum > 0.5 && iPart > 0.5 && iPart < 1.5) {
      float t = iPhase;                              // 0 at base, 1 at tip
      float ph = t * uWaveNum * TAU - uTime * uBeatFreq * TAU;

      // Anchored at the base, growing smoothly outward.
      float env = smoothstep(0.0, 0.55, t) * (0.35 + 0.65 * t);

      // The whip runs mainly in -z with a y sweep, so the tangent is
      // dominated by z: bend in x and y, weighted by the local slope.
      float bend = sin(ph) * uBeatAmp * env;
      p.x += bend;
      p.y += bend * uSlope * 0.60;
    }

    // --- Membrane breathing ----------------------------------------------
    if (uHasMembrane > 0.5 && iPart < 0.5) {
      float ripple = sin(iPhase * 10.0 - uTime * uBeatFreq * TAU * 0.5);
      p.xy *= 1.0 + ripple * uBreathe;
    }

    vec3 rp = uRot * p;

    /* Growth. Applied to the position only, so the organism opens out from its
       own centre while the individual particles keep their size. Scaling the
       point size too would look like a camera zoom; this looks like the thing
       itself arriving. */
    rp *= uGrow;

    // --- Instance basis ---------------------------------------------------
    // Orient each particle outward from the cell axis so its facets catch
    // light differently as the model turns. This is what reads as 3D.
    vec3 axis  = normalize(iPos + vec3(0.0, 0.0, 0.001));
    vec3 up    = vec3(0.0, 0.0, 1.0);
    vec3 right = normalize(cross(up, axis) + vec3(0.001));
    vec3 fwd   = cross(axis, right);
    mat3 basis = mat3(right, fwd, axis);

    float s = iSize * uPointSize * uScale;
    vec3 local  = basis * (position * s);
    vec3 world  = (rp + local / uScale) * uScale;

    vNormal = normalize(uRot * (basis * normal));
    vHue    = iHue;

    // Depth fade, from the rotated organism-space position.
    //
    // uHalfExtent is supplied by the renderer from the model's own bounds.
    // Hardcoding it to the parasite's size made a longer model clamp to
    // all-or-nothing, which is why the DNA helix lost its far end.
    float depth = clamp((rp.z + uHalfExtent) / (2.0 * uHalfExtent), 0.0, 1.0);
    // Dim the ambient dust so it never competes with the cell.
    float partFade = (iPart > 3.5) ? 0.34 : 1.0;
    // Particles thin out while scattered: the cloud should lose density as
    // it opens up, which is what sells the dispersal.
    vAlpha = uOpacity * partFade * (0.10 + depth * 0.62) * (1.0 - uScatter * 0.45);

    gl_Position = projectionMatrix * modelViewMatrix * vec4(world, 1.0);
  }
`;

const FRAG = /* glsl */`
  precision highp float;

  uniform vec3  uColors[7];
  uniform float uMono;       // 0 = brand colour, 1 = monochrome
  uniform float uMonoLift;   // brightness scale in mono
  uniform float uMonoInvert; // 1 on a light ground, 0 on the void
  uniform vec3  uKeyDir, uFillDir, uRimDir;
  uniform vec3  uFillColor, uRimColor;
  uniform float uEmissive;

  varying vec3  vNormal;
  varying float vHue;
  varying float vAlpha;

  void main() {
    int  idx  = int(vHue + 0.5);
    vec3 base = uColors[0];
    for (int i = 0; i < 7; i++) {
      if (i == idx) base = uColors[i];
    }

    vec3 N = normalize(vNormal);

    // Three-point rig: this is what gives the faceted, catching-the-light
    // quality the reference has.
    float key  = max(dot(N, normalize(uKeyDir)),  0.0);
    float fill = max(dot(N, normalize(uFillDir)), 0.0) * 0.40;
    float rim  = pow(1.0 - max(dot(N, normalize(uRimDir)), 0.0), 3.0) * 0.55;

    vec3 lit = base * (0.16 + key * 0.78)
             + base * fill
             + uRimColor * rim
             + base * uEmissive;

    // Monochrome. This is NOT a flat desaturation: it keeps the lighting term,
    // so the faceted, catching-the-light quality survives. That matters because
    // the reference micrograph is itself monochrome, and flat greyscale would
    // throw away exactly the modelling that makes this read as a solid object.
    if (uMono > 0.5) {
      float lum = dot(lit, vec3(0.2126, 0.7152, 0.0722));

      // Contrast curve FIRST. Stacking 16k particles with normal blending
      // averages toward the mean, which flattens the model into a blob; a
      // gentle S-curve pushes lit faces toward white and shadowed faces toward
      // black, so the faceting survives the accumulation.
      lum = clamp(lum, 0.0, 1.0);
      lum = pow(lum, 1.25);                    // deepen the shadow side
      lum = smoothstep(0.02, 0.92, lum);       // separate the mid-tones

      // uMonoLift now BRIGHTENS TOWARD WHITE rather than scaling past it, so
      // no setting can clip the whole body to flat white.
      lum = mix(lum, 1.0, clamp((uMonoLift - 1.0) * 0.5, 0.0, 0.45));

      // On a light ground white particles vanish, so invert: the specimen
      // reads dark-on-light, the way a printed micrograph does.
      lum = mix(lum, 1.0 - lum, uMonoInvert);
      lit = vec3(lum);
    }

    gl_FragColor = vec4(lit, vAlpha);
  }
`;

/* --------------------------------------------------------------------------
   Scene
   -------------------------------------------------------------------------- */
export class LeishmaniaWebGL {
  constructor(canvas, opts = {}) {
    this.canvas = canvas;
    this.opts = Object.assign({
      count: 16000,
      beatAmp: 0.62,
      beatFreq: 1.05,
      waveNum: 1.55,
      breathe: 0.05,
      slope: 0.55,
      pointSize: 0.034,   // fraction of organism length — see _build
      opacity: 1,
      emissive: 0.03,
      autoRotate: 0,       // no turntable: the flagellum provides the life
      /* Seconds to hold the initial pose before auto-rotation starts. */
      autoRotateDelay: 0,
      /* Which local axis the turntable turns around. 'y' is the usual
         upright spin; 'z' turns a subject around its own long axis, which is
         how a standing helix reads as a kebab skewer rather than sweeping its
         axis through the frame. */
      autoRotateAxis: 'y',
      sway: 0,             // no idle camera wander either
      framing: 1,          // >1 pulls the camera back, leaving margin
      rotX: -0.34,         // initial viewing tilt
      rotY: 0.45,
      offsetX: 0,          // slide the subject across the frame, in
                           // fractions of the view's half-width
      offsetY: 0,          // slide it vertically, in fractions of half-height
      showAmbient: true,
      paletteMode: 'brand',   // brand | mono
      /* Optional per-model palette. Seven swatches in the same order as the
         shader's hue slots; when omitted the shared brand palette is used. */
      paletteHex: null,
      stage: null,            // a stage from stages.js
      stageNext: null,        // the stage being morphed toward
      scatterAmount: 2.2,     // dispersal distance, organism units
      // Upper bound on particles when a morph is active (2x generation).
      morphCap: 18000,
      monoLift: 1.0,
      model: {},
      // Which builder to use. Defaults to the parasite, so existing
      // callers need no change.
      modelSource: null,        // e.g. window.DnaModel
      // Particle tag -> index, supplied by the model's owner.
      partMap: null,
      // Whether the shader should animate a flagellum and a membrane.
      // DNA sets both false: it has neither.
      hasFlagellum: true,
      hasMembrane: true,
      theme: (document.documentElement.getAttribute('data-theme') || 'dark')
    }, opts);

    this.renderer = new THREE.WebGLRenderer({
      canvas, antialias: true, alpha: true, powerPreference: 'high-performance'
    });
    this.renderer.setClearColor(0x000000, 0);
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(38, 1, 0.1, 200);

    // Initial viewing angle. The defaults suit the parasite, which reads well
    // on a diagonal. An upright model such as a helix wants to be closer to
    // face-on, so the angle is an option rather than a constant.
    const rx = this.opts.rotX === undefined ? -0.34 : this.opts.rotX;
    const ry = this.opts.rotY === undefined ? 0.45 : this.opts.rotY;
    this.rot = { x: rx, y: ry, z: 0 };
    this.targetRot = { x: rx, y: ry, z: 0 };
    this.dragging = false;
    this.frozen = false;
    this.clock = new THREE.Clock();
    this._rot = new THREE.Matrix3();
    this._m4 = new THREE.Matrix4();
    this._euler = new THREE.Euler();

    this._build();
    this.resize();

    this._onResize = () => this.resize();
    window.addEventListener('resize', this._onResize);
  }

  _build() {
    if (this.mesh) {
      this.scene.remove(this.mesh);
      this.mesh.geometry.dispose();
      this.mesh.material.dispose();
      this.mesh = null;
    }

    // Two builds: the current stage and the one being morphed toward.
    //
    // COST: with a morph target present we generate and upload the cloud
    // twice, so the effective instance count is 2x. A software rasteriser
    // (SwiftShader, i.e. any machine without GPU acceleration) cannot fill
    // 40k overlapping translucent quads and the frame never completes. So
    // when a second stage is present the count is held to a cap. Rendering
    // fewer particles is strictly better than rendering nothing.
    const wantsMorph = !!(this.opts.stage && this.opts.stageNext &&
                          this.opts.stageNext !== this.opts.stage);
    let count = this.opts.count;
    if (wantsMorph && count > this.opts.morphCap) count = this.opts.morphCap;

    const base = Object.assign({ count: count }, this.opts.model);
    const stageA = this.opts.stage || null;
    const stageB = this.opts.stageNext || stageA;

    // Which model builder to use. Anything that returns
    // { particles, meta } with position/hue/size/part on each particle works.
    const source = this.opts.modelSource || window.LeishmaniaModel;
    if (!source || typeof source.build !== 'function') return;

    const builtA = source.build(
      Object.assign({}, base, stageA ? { stage: stageA } : {}));
    const builtB = (stageA && stageB && stageB !== stageA)
      ? source.build(Object.assign({}, base, { stage: stageB }))
      : builtA;

    const built = builtA;
    this.meta = built.meta;

    const opts = built.meta.options;
    let pts = built.particles;
    if (!this.opts.showAmbient) pts = pts.filter(p => p.part !== 'ambient');

    // --- Frame the organism ------------------------------------------------
    // Fit to the CELL, not to the ambient dust: dust should spill out of
    // frame, which is what gives the sense of a field around the subject.
    // Real bounding box of the CELL (ambient dust is excluded on purpose:
    // dust should spill past the frame, which is what reads as a field
    // around the subject).
    const cell = pts.filter(p => p.part !== 'ambient');
    let bxMinZ = 1e9, bxMaxZ = -1e9, bxMaxX = 0, bxMaxY = 0;
    for (let i = 0; i < cell.length; i++) {
      const q = cell[i];
      if (q.z < bxMinZ) bxMinZ = q.z;
      if (q.z > bxMaxZ) bxMaxZ = q.z;
      const ax = Math.abs(q.x), ay = Math.abs(q.y);
      if (ax > bxMaxX) bxMaxX = ax;
      if (ay > bxMaxY) bxMaxY = ay;
    }
    this.bounds = {
      length: Math.max(0.001, bxMaxZ - bxMinZ),
      halfWidth: Math.max(0.001, Math.max(bxMaxX, bxMaxY)),
      centerZ: (bxMinZ + bxMaxZ) / 2
    };
    this.organismLength = this.bounds.length;

    // World scale: map the organism onto ~6.4 world units.
    const WORLD = 6.4;
    const scale = WORLD / this.organismLength;
    this._scale = scale;

    const n = pts.length;
    const iPos  = new Float32Array(n * 3);
    const iHue  = new Float32Array(n);
    const iSize = new Float32Array(n);
    const iPhase = new Float32Array(n);
    const iPart = new Float32Array(n);

    // Particle tag -> index. Supplied by the model, because the categories
    // belong to the organism, not to the renderer.
    //
    // There used to be a hard-coded parasite map here as a fallback. Once more
    // than one model existed that became a SECOND source of truth for the
    // parasite's tags, free to drift from model.js — and it had already
    // drifted (it lacked `collar`). The map is now required, and a model that
    // forgets one fails loudly instead of being rendered with wrong indices.
    const PART = this.opts.partMap ||
      (source && source.PART_MAP) || null;
    if (!PART) {
      throw new Error(
        'LeishmaniaWebGL: no partMap supplied and the model does not export ' +
        'PART_MAP. Every model must map its particle tags to indices.');
    }

    for (let i = 0; i < n; i++) {
      const p = pts[i];
      iPos[i * 3] = p.x;
      iPos[i * 3 + 1] = p.y;
      iPos[i * 3 + 2] = p.z;

      iHue[i] = p.hue;
      iSize[i] = p.size;
      iPart[i] = PART[p.part] != null ? PART[p.part] : 0;

      if (p.part === 'flagellum') {
        // The along-the-whip parameter the model already computed: 0 at the
        // attachment, 1 at the tip.
        //
        // Deriving this from z was wrong TWICE OVER, and the two faults drove
        // every flagellum particle to phase 0:
        //   · the whip extends toward NEGATIVE z, so (p.z - elong) was always
        //     negative and the clamp flattened the whole set to 0;
        //   · `elong` read the global elongation option rather than the
        //     stage's own ratio, so the offset was wrong for every stage.
        // The shader's envelope is exactly 0 at phase 0, so the flagellum had
        // an amplitude of exactly zero: it could not move at all. Meanwhile
        // the body kept rippling, because membrane breathing keys off iPart.
        // That is precisely the reported symptom — the cell moved, the
        // flagellum did not.
        iPhase[i] = (p.t === undefined) ? 0 : Math.min(1, Math.max(0, p.t));
      } else {
        // For the body: 0 at the anterior tip, 1 at the posterior. Uses the
        // STAGE's ratio, which is what describes the body's length now.
        const stageRatio = built.meta.ratio || opts.elongation || 1;
        iPhase[i] = Math.min(1, Math.max(0, (p.z / stageRatio + 1) / 2));
      }
    }

    // Centre the organism on its bounding box along Z, so the flagellum does
    // not push the cell off-centre in frame. Done AFTER the arrays are filled
    // (an earlier version ran this before `n` and `iPos` existed, which threw
    // a temporal-dead-zone ReferenceError and silently killed the renderer).
    const cz = this.bounds.centerZ;
    for (let i = 0; i < n; i++) iPos[i * 3 + 2] -= cz;

    // A 4-sided pyramid: it has facets, so lighting changes as it turns.
    // Geometry radius 1 means `iSize` is directly the on-screen radius.
    const geo = new THREE.ConeGeometry(1.0, 1.6, 4, 1, false);
    geo.computeVertexNormals();

    const inst = new THREE.InstancedBufferGeometry();
    inst.index = geo.index;
    inst.attributes.position = geo.attributes.position;
    inst.attributes.normal = geo.attributes.normal;
    // Stage B positions. Counts can differ between stages only if a caller
    // misconfigures them, so this reuses stage A's parsed particle list and
    // falls back to the same point when a stage has fewer.
    const iPos2 = new Float32Array(n * 3);
    const iScat = new Float32Array(n * 3);
    const bPts = builtB.particles;
    for (let i = 0; i < n; i++) {
      const q = bPts[i] || pts[i];
      iPos2[i * 3] = q.x;
      iPos2[i * 3 + 1] = q.y;
      iPos2[i * 3 + 2] = q.z - cz;
      // A fixed per-particle direction, so the dispersal is reproducible.
      const sx = Math.sin(i * 12.9898) * 43758.5453;
      const sy = Math.sin(i * 78.2330) * 43758.5453;
      const sz = Math.sin(i * 39.4250) * 43758.5453;
      iScat[i * 3]     = (sx - Math.floor(sx)) * 2 - 1;
      iScat[i * 3 + 1] = (sy - Math.floor(sy)) * 2 - 1;
      iScat[i * 3 + 2] = (sz - Math.floor(sz)) * 2 - 1;
    }

    inst.setAttribute('iPos', new THREE.InstancedBufferAttribute(iPos, 3));
    inst.setAttribute('iPos2', new THREE.InstancedBufferAttribute(iPos2, 3));
    inst.setAttribute('iScat', new THREE.InstancedBufferAttribute(iScat, 3));
    inst.setAttribute('iHue', new THREE.InstancedBufferAttribute(iHue, 1));
    inst.setAttribute('iSize', new THREE.InstancedBufferAttribute(iSize, 1));
    inst.setAttribute('iPhase', new THREE.InstancedBufferAttribute(iPhase, 1));
    inst.setAttribute('iPart', new THREE.InstancedBufferAttribute(iPart, 1));
    inst.instanceCount = n;

    const light = this.opts.theme === 'light';
    this.material = new THREE.ShaderMaterial({
      vertexShader: VERT,
      fragmentShader: FRAG,
      transparent: true,
      depthWrite: false,
      // Normal blending in BOTH themes. Additive made thousands of overlapping
      // particles saturate to white, erasing the palette and the organelles.
      blending: THREE.NormalBlending,
      uniforms: {
        uTime:     { value: 0 },
        uBeatAmp:  { value: this.opts.beatAmp },
        uBeatFreq: { value: this.opts.beatFreq },
        uWaveNum:  { value: this.opts.waveNum },
        uBreathe:  { value: this.opts.breathe },
        uSlope:    { value: this.opts.slope },
        // 1 = animate, 0 = leave alone. Lets a model with no flagellum
        // or membrane use the same shader without branching on part ids.
        uHalfExtent: { value: Math.max(0.5, (this.bounds ? this.bounds.length : 12) / 2) },
        uHasFlagellum: { value: this.opts.hasFlagellum ? 1 : 0 },
        uHasMembrane:  { value: this.opts.hasMembrane ? 1 : 0 },
        // 1 = normal size. Lower shrinks the organism toward its own centre,
        // so animating it up from 0 makes the model grow outward.
        uGrow:     { value: 1 },
        uMorph:    { value: 0 },
        uScatter:  { value: 0 },
        uScatterAmt: { value: this.opts.scatterAmount },
        uPointSize:{ value: this.opts.pointSize },
        uOpacity:  { value: this.opts.opacity },
        uEmissive: { value: this.opts.emissive },
        uScale:    { value: scale },
        uRot:      { value: this._rot },
        uColors:   { value: (this.opts.paletteHex || PALETTE_HEX).map(h => new THREE.Color(h)) },
        uMono:     { value: this.opts.paletteMode === 'mono' ? 1 : 0 },
        uMonoLift: { value: this.opts.monoLift },
        uMonoInvert: { value: light ? 1 : 0 },
        uKeyDir:   { value: new THREE.Vector3(0.55, 0.75, 0.65) },
        uFillDir:  { value: new THREE.Vector3(-0.75, -0.25, 0.45) },
        uRimDir:   { value: new THREE.Vector3(0.0, 0.0, -1.0) },
        uFillColor:{ value: new THREE.Color(0x8899ff) },
        uRimColor: { value: new THREE.Color(light ? 0x38b6ff : 0xffffff) }
      }
    });

    this.mesh = new THREE.Mesh(inst, this.material);
    this.mesh.frustumCulled = false;
    this.scene.add(this.mesh);

    // Frame the camera to the fitted world size.
    // Fit the CAMERA to the organism rather than a guessed distance.
    // The cell is ~2.2:1 and the flagellum roughly doubles its length, so we
    // frame the long axis and let the viewport aspect decide which side binds.
    this._fitCamera();
    this.camera.updateProjectionMatrix();

    // A rebuild recreates the material, so the palette MUST be re-applied or
    // the colour mode silently reverts. cycle.js calls setStages() during
    // start-up, which rebuilds: without this the monochrome state was thrown
    // away and the organism came back coloured and washed out.
    this._applyPalette();

    // Same trap, same fix, for growth. A rebuild would otherwise snap the
    // organism back to full size, so a model switch during a grow animation
    // would pop. Re-applied from the stored option.
    if (this.material && this.material.uniforms) {
      this.material.uniforms.uGrow.value =
        this.opts.grow === undefined ? 1 : this.opts.grow;
    }
  }

  set(key, value) {
    this.opts[key] = value;
    if (key === 'showAmbient') { this._build(); return; }
    if (key === 'paletteMode' || key === 'monoLift' || key === 'paletteHex') {
      this._applyPalette();
      return;
    }
    const u = this.material && this.material.uniforms;
    if (!u) return;
    const map = {
      beatAmp: 'uBeatAmp', beatFreq: 'uBeatFreq', waveNum: 'uWaveNum',
      breathe: 'uBreathe', pointSize: 'uPointSize', opacity: 'uOpacity',
      slope: 'uSlope',
      grow: 'uGrow',
      emissive: 'uEmissive'
    };
    if (map[key]) u[map[key]].value = value;
  }

  /* Drive the morph. `f` is 0..1 between the two stages currently built, and
     `scatter` is the 0..1 dispersal amount. Both are uniforms, so this is
     cheap enough to call every frame. */
  setMorph(f, scatter) {
    const u = this.material && this.material.uniforms;
    if (!u) return;
    u.uMorph.value = Math.max(0, Math.min(1, f));
    u.uScatter.value = Math.max(0, Math.min(1, scatter || 0));
  }

  /* Swap in a new pair of stages. This rebuilds the buffers, so call it only
     when the pair actually changes — not every frame. */
  setStages(stageA, stageNext) {
    this.opts.stage = stageA;
    this.opts.stageNext = stageNext;
    this._build();
  }

  /* Switch colour mode without rebuilding the cloud: only uniforms change,
     which keeps the toggle instant even at 40k particles. */
  _applyPalette() {
    const u = this.material && this.material.uniforms;
    if (!u) return;
    const mono = this.opts.paletteMode === 'mono';
    u.uMono.value = mono ? 1 : 0;
    u.uMonoLift.value = this.opts.monoLift;
    u.uMonoInvert.value = this.opts.theme === 'light' ? 1 : 0;
    // In mono the rim light stays neutral; the brand accent would tint the greys.
    u.uRimColor.value = new THREE.Color(
      mono ? 0xffffff : (this.opts.theme === 'light' ? 0x38b6ff : 0xffffff));

    const swatches = this.opts.paletteHex || PALETTE_HEX;
    if (u.uColors && u.uColors.value) {
      for (let i = 0; i < u.uColors.value.length && i < swatches.length; i++) {
        u.uColors.value[i].set(swatches[i]);
      }
    }
  }

  setModel(partial) {
    this.opts.model = Object.assign({}, this.opts.model, partial);
    this._build();
  }

  /* Swap the whole subject: a different builder, its part map, which motion
     the shader should apply, the camera pose and the framing. Bundled into one
     call because doing it field by field would rebuild the cloud several
     times and leave the camera briefly pointed at nothing.

     `opts.model` is REPLACED, not merged — the outgoing organism's knobs
     (elongation, flagellum length—¦) mean nothing to the incoming one, and
     carrying them over silently is how a model ends up half-configured. */
  setOrganism(opts) {
    const o = opts || {};
    this.opts.modelSource  = o.modelSource === undefined ? null : o.modelSource;
    this.opts.partMap      = o.partMap === undefined ? null : o.partMap;
    this.opts.hasFlagellum = o.hasFlagellum === undefined ? true : !!o.hasFlagellum;
    this.opts.hasMembrane  = o.hasMembrane === undefined ? true : !!o.hasMembrane;
    this.opts.model        = o.model || {};
    if (o.framing !== undefined) this.opts.framing = o.framing;
    if (o.rotX !== undefined || o.rotY !== undefined) {
      const rx = o.rotX === undefined ? this.rot.x : o.rotX;
      const ry = o.rotY === undefined ? this.rot.y : o.rotY;
      this.rot.x = rx; this.rot.y = ry; this.rot.z = 0;
      this.targetRot.x = rx; this.targetRot.y = ry; this.targetRot.z = 0;
    }
    this._build();
    this.resize();
  }

  setTheme(theme) {
    this.opts.theme = theme;
    this._build();
    this._applyPalette();
  }

  resize() {
    const rect = this.canvas.getBoundingClientRect();
    const w = Math.max(1, Math.round(rect.width));
    const h = Math.max(1, Math.round(rect.height));
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    this._fitCamera();
    this.camera.updateProjectionMatrix();
  }

  /* Frame the camera on the organism's real bounding box. Called from both
     _build() and resize(), because a viewport change alters which axis binds.
     Safe to call before _build() has run. */
  _fitCamera() {
    if (!this.bounds) return;
    const scale = this._scale || 1;
    const aspect = Math.max(0.35, this.camera.aspect);
    const fovRad = this.camera.fov * Math.PI / 180;
    // `framing` is how much room to leave around the organism. 1.0 fills the
    // canvas; larger values pull the camera back. A background layer behind
    // text wants a good deal of margin so the copy stays legible over it.
    const framing = this.opts.framing || 1;
    const halfW = (this.bounds.length / 2) * 1.18 * scale;
    const halfH = this.bounds.halfWidth * 1.55 * scale;
    const fromWidth  = halfW / (Math.tan(fovRad / 2) * aspect);
    const fromHeight = halfH / Math.tan(fovRad / 2);
    const dist = Math.max(fromWidth, fromHeight) * framing;

    // `offsetX` slides the organism sideways without changing its size or
    // introducing perspective skew.
    //
    // This is done through the PROJECTION, not by moving the camera and aiming
    // it back. Re-aiming cancels the shift entirely — an earlier version did
    // `position.set(dx,0,dist); lookAt(0,0,0)`, and the sweep showed offsetX
    // moving the subject by 2% instead of the expected 40%.
    //
    // setViewOffset changes what the camera sees without touching where it
    // points, so the shift cannot be undone by anything downstream.
    //
    // offsetX is a fraction of the view's HALF-WIDTH: +0.5 slides the subject
    // half a screen to the right, at any resolution or aspect.
    const fullW = 2 * Math.tan(fovRad / 2) * aspect * dist;
    const fullH = 2 * Math.tan(fovRad / 2) * dist;
    // NEGATED on purpose: setViewOffset moves the WINDOW, so shifting the
    // window right slides the subject LEFT. A positive offsetX must move the
    // organism right, so the sign is flipped here rather than at every call
    // site — an earlier version had it the wrong way round and pushed the
    // organism off the left edge.
    const ox = -(this.opts.offsetX || 0) * (fullW / 2);
    /* Same sign rule vertically: setViewOffset moves the WINDOW, so a negative
       y offset slides the subject DOWN. A positive offsetY therefore means
       "place it lower in the frame", which is what the closing section asks
       for. */
    const oy = -(this.opts.offsetY || 0) * (fullH / 2);
    this.camera.position.set(0, 0, dist);
    this.camera.setViewOffset(fullW, fullH, ox, oy, fullW, fullH);
    this.camera.lookAt(0, 0, 0);
  }

  start() {
    const loop = () => {
      this._raf = requestAnimationFrame(loop);
      this._frame();
    };
    loop();
  }

  /* Render one frame and immediately read it back as a PNG data URL.
     ---------------------------------------------------------------------
     WHY THIS EXISTS RATHER THAN canvas.toDataURL() AT THE CALL SITE

     The WebGL context is created WITHOUT `preserveDrawingBuffer`, which is the
     right default: keeping the buffer alive costs a copy every frame, for the
     sake of a button that is pressed rarely.

     The consequence is that the drawing buffer is CLEARED after the browser
     composites it. Calling canvas.toDataURL() from a click handler therefore
     reads a buffer that has already been discarded, and the export comes out
     entirely black — which is exactly what was reported.

     Two ways to fix it:
       · preserveDrawingBuffer: true  — pays the cost on EVERY frame, forever
       · render, then read, in the SAME task — pays it once, on click

     This is the second. Because the read happens in the same synchronous block
     as the render, the buffer has not been composited yet and is still intact.

     The alternative — hooking into requestAnimationFrame after the next
     _frame() — was rejected as unreliable: the loop schedules the next frame
     itself, so there is no safe point to interleave without racing it. */
  capture(opts) {
    const o = opts || {};
    // Redraw immediately before reading. One extra frame during a click is
    // invisible, and it guarantees the buffer holds current content rather
    // than whatever survived from the last animation frame.
    this._frame();

    /* COMPOSITE ONTO AN OPAQUE BACKGROUND.
       ------------------------------------------------------------------
       The context is created with `alpha: true` and a fully transparent clear
       colour, because on the site the organism has to float over the page and
       the CSS supplies the black. That is correct for display.

       It is wrong for an exported file. A PNG keeps the transparency, so a
       particle that was dazzling white against black becomes pale grey against
       whatever the viewer's background is — nearly invisible on white. The
       first version of this fix exported exactly that.

       So the captured frame is drawn onto a solid background matching the
       current theme. Pass { background: 'transparent' } to keep the alpha. */
    const src = this.renderer.domElement;
    const w = src.width, h = src.height;

    const out = document.createElement('canvas');
    out.width = w;
    out.height = h;
    const ctx = out.getContext('2d');

    const bg = o.background === undefined
      ? (this.opts.theme === 'light' ? '#ffffff' : '#000000')
      : o.background;

    if (bg !== 'transparent') {
      ctx.fillStyle = bg;
      ctx.fillRect(0, 0, w, h);
    }
    ctx.drawImage(src, 0, 0);

    return out.toDataURL('image/png');
  }

  _frame() {
    const t = this.clock.getElapsedTime();
    const spinAxis = this.opts.autoRotateAxis || 'y';
    const spinDelay = this.opts.autoRotateDelay || 0;
    if (!this.dragging && !this.frozen && t >= spinDelay) {
      this.targetRot[spinAxis] += this.opts.autoRotate * 0.016;
    }

    // Ease, so drag and auto-rotate blend instead of fighting.
    this.rot.x += (this.targetRot.x - this.rot.x) * 0.075;
    this.rot.y += (this.targetRot.y - this.rot.y) * 0.075;
    this.rot.z += (this.targetRot.z - this.rot.z) * 0.075;

    // Idle sway. OFF by default: the organism should be still apart from its
    // flagellum. Set opts.sway > 0 to reintroduce a slow wander.
    const swayAmt = this.opts.sway || 0;
    const swayX = swayAmt ? Math.sin(t * 0.26) * 0.05 * swayAmt : 0;
    const swayY = swayAmt ? Math.sin(t * 0.17) * 0.032 * swayAmt : 0;

    this._euler.set(this.rot.x + swayX, this.rot.y + swayY, this.rot.z);
    this._m4.makeRotationFromEuler(this._euler);
    this._rot.setFromMatrix4(this._m4);
    this.material.uniforms.uTime.value = t;

    this.renderer.render(this.scene, this.camera);
  }

  destroy() {
    window.removeEventListener('resize', this._onResize);
    if (this._raf) cancelAnimationFrame(this._raf);
    if (this.mesh) { this.mesh.geometry.dispose(); this.mesh.material.dispose(); }
    this.renderer.dispose();
  }
}

export function isSupported() {
  try {
    const c = document.createElement('canvas');
    return !!(window.WebGLRenderingContext &&
      (c.getContext('webgl2') || c.getContext('webgl')));
  } catch (e) { return false; }
}
