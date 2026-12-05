// Renders HTML files to PDF with the pre-installed Chromium (Playwright). Usage: node render_pdf.js manifest.json
// manifest: [{html, pdf, landscape}] ; writes <pdf> for each entry. One browser for all, sequentially.
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const items = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  const ctx = await browser.newContext();
  let n = 0;
  for (const it of items) {
    const page = await ctx.newPage();
    await page.goto('file://' + it.html, { waitUntil: 'load' });
    await page.pdf({
      path: it.pdf, format: 'A4', landscape: !!it.landscape, printBackground: true,
      margin: { top: '12mm', bottom: '15mm', left: '11mm', right: '11mm' },
    });
    await page.close();
    n++;
    if (n % 10 === 0) console.log('rendered ' + n + '/' + items.length);
  }
  console.log('rendered ' + n + '/' + items.length + ' done');
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
