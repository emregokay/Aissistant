import { chromium, report } from "./lib.mjs";

const which = process.argv.slice(2);
const R = report();
const browser = await chromium.launch();
const all = ["list", "record", "dashboard", "hub", "settings", "wizard", "press"];
for (const name of which.length ? which : all) {
  try {
    const mod = await import(`./${name}.mjs`);
    await mod.run(browser, R);
  } catch (error) {
    R.check(name, "the run reached its end", false, String(error).slice(0, 900));
  }
}
await browser.close();
process.exitCode = R.print() ? 1 : 0;
