// Prüft unsere Fassung gegen das Original: node ubuntu/pruefen.cjs <original-core.js>
// 1. Layout: Original und optimierte Fassung müssen exakt dasselbe liefern.
// 2. Mit Electron gestartet: Programm öffnet, zeichnet, verschiebt eine Station und zeichnet danach korrekt.
const fs = require('fs'), path = require('path'), vm = require('vm'), src = path.join(__dirname, '..', 'src');
if (process.versions.electron) {
  const { app, BrowserWindow } = require('electron'); const end = (c, t) => { console.log(t); app.exit(c); };
  setTimeout(() => end(1, 'Programmstart: Zeitüberschreitung'), 40000);
  require(path.join(src, 'main.js'));
  app.whenReady().then(async () => {
    try {
      let w; for (let i = 0; i < 100 && !(w = BrowserWindow.getAllWindows()[0]); i++) await new Promise(r => setTimeout(r, 100));
      const js = c => w.webContents.executeJavaScript(c); for (let i = 0; i < 100 && !(await js('!!(window.App && App.doc && App.L)').catch(() => 0)); i++) await new Promise(r => setTimeout(r, 100));
      const r = await js(`(async () => {
        const W = () => new Promise(r => setTimeout(r, 300)), cv = document.getElementById('cv'), P = (t, x, y) => cv.dispatchEvent(new PointerEvent(t, { clientX: x, clientY: y, button: 0, pointerId: 1, bubbles: true })); cv.setPointerCapture = () => {};
        const same = () => { const r = LW.draw(App.doc); return ['base', 'top'].every(k => { const g = document.getElementById(k).cloneNode(false); g.innerHTML = r[k]; return g.isEqualNode(document.getElementById(k)); }); };
        App.doc = LW.normalize(JSON.parse(JSON.stringify(LW.sample()))); App.sel = []; App.refresh(); await W(); App.fit(); await W(); if (!same()) return 'Zeichnung weicht ab';
        const s = App.doc.stations[5], m = App.L.M.get(s.id), b = document.getElementById('stage').getBoundingClientRect(), x = b.left + m.cx * App.view.k + App.view.x, y = b.top + m.cy * App.view.k + App.view.y, x0 = s.x;
        P('pointerdown', x, y); for (let i = 1; i < 6; i++) P('pointermove', x + i * 15, y + i * 9); P('pointerup', x + 75, y + 45); await W(); App.sel = []; App.refresh(); await W();
        return s.x === x0 ? 'Station lässt sich nicht verschieben' : same() ? '' : 'Zeichnung nach dem Verschieben weicht ab'; })()`);
      end(r ? 1 : 0, 'Programmstart: ' + (r || 'in Ordnung'));
    } catch (e) { end(1, 'Programmstart: ' + e.message); }
  });
} else {
  const load = f => { const w = {}, c = vm.createContext({ window: w }); for (const p of [f, path.join(src, 'sample.js')]) vm.runInContext(fs.readFileSync(p, 'utf8'), c); return w.LW; };
  const O = load(process.argv[2]), N = load(path.join(src, 'core.js')); let seed = 7, bad = 0; const R = () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff, n = 150;
  const run = (L, j) => { try { return JSON.stringify(L.layout(L.normalize(JSON.parse(j))), (k, v) => (v instanceof Map || v instanceof Set || Object.prototype.toString.call(v).match(/Map|Set/) ? [...v] : v)); } catch (e) { return 'Fehler: ' + e.message; } };
  for (let i = 0; i < n; i++) {
    const d = O.sample(); for (let j = 0; j < i % 3; j++) O.insert(d, O.normalize(JSON.parse(JSON.stringify(O.sample()))), 300 + R() * 1100, R() * 600, false);
    for (const s of d.stations) if (R() < 0.3) { s.x += Math.round(R() * 10 - 5) * 20; s.y += Math.round(R() * 10 - 5) * 20; }
    for (const l of d.lines) for (const r of l.routes) for (let q = 1; q < r.length; q++) if (R() < 0.07) d.edges[O.key(r[q - 1], r[q])] = { state: 'closed', sev: R() < 0.7, note: R() < 0.6 ? 'gesperrt' : '' };
    d.set.along = R() < 0.5; const j = JSON.stringify(d); if (run(O, j) !== run(N, j)) bad++;
  }
  console.log(`Layoutvergleich: ${n} Pläne, ${bad} Abweichungen`); process.exit(bad ? 1 : 0);
}
