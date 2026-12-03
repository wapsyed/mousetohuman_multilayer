(function () {
  'use strict';
  var root = document.documentElement;
  var btns = Array.prototype.slice.call(document.querySelectorAll('.theme-btn'));
  if (!btns.length) return;

  function label() {
    var dark = root.dataset.theme !== 'light';
    btns.forEach(function (b) {
      b.setAttribute('aria-label', dark ? 'Switch to light theme' : 'Switch to dark theme');
      b.setAttribute('aria-pressed', String(dark));
    });
  }

  function toggle() {
    var next = root.dataset.theme === 'light' ? 'dark' : 'light';
    root.dataset.theme = next;
    try { localStorage.setItem('m2h-theme', next); } catch (e) {}
    label();
  }

  btns.forEach(function (b) { b.addEventListener('click', toggle); });
  label();
})();
