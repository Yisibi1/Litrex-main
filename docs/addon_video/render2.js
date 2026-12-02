const { chromium } = require('playwright');
const [,, mode, outDir] = process.argv;
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 540, height: 960 }, deviceScaleFactor: mode === 'preview' ? 1 : 2 });
  p.on('pageerror', e => console.error('PAGEERR', e.message));
  await p.goto(''file://' + require('path').resolve(__dirname, 'addon_tutorial.html') + '?capture'');
  await p.evaluate(() => window.__ready);
  const D = await p.evaluate(() => window.DURATION);
  const fps = 30;
  const times = mode === 'preview' ? [1.2, 3.2, 5.0, 6.0, 7.5, 8.4, 9.0, 9.5, 10.5, 11.6, 12.6, 14.5, 16.4, 20.6, 31.0, 34.0, 37.2, 39.5]
    : Array.from({ length: Math.round(D * fps) }, (_, i) => i / fps);
  let i = 0;
  for (const t of times) {
    await p.evaluate(t => window.render(t), t);
    const name = mode === 'preview' ? `t${t.toFixed(1)}.png` : `f${String(i).padStart(4, '0')}.png`;
    await p.screenshot({ path: `${outDir}/${name}` });
    i++;
  }
  console.log('duration', D, 'frames', i);
  await b.close();
})();
