// What the laid-down day looks like: who passes whom and where, stands, trains running at once.
import { BOOK, CLASSES } from './settings.mjs';

// [{by, held, st, k}] indices into plans: `by` arrives after `held` and goes on before it, the same way.
export function overtakes(w, plans) {
  const at = new Map();
  plans.forEach(({ tr, p }, i) => {
    const N = tr.nodes, seen = new Array(N.length);
    p.stands.forEach((s, x) => { seen[s.k] = [s.arr, s.dep]; const r = p.runs[x]; if (r) for (let k = s.k + 1; k < s.k + r.run.span; k++) { const m = r.at + r.run.marks[k - s.k]; seen[k] = [m, m]; } });
    seen.forEach((v, k) => { if (k === N.length - 1) return; const key = `${N[k].st}>${N[k + 1].st}`; if (!at.has(key)) at.set(key, []); at.get(key).push({ i, k, arr: k === 0 && !tr.entry ? Infinity : v[0], dep: v[1], rank: tr.rank, st: N[k].st }); });
  });
  const out = [];
  for (const list of at.values()) {
    list.sort((a, b) => a.dep - b.dep);
    list.forEach((h, y) => { for (let z = y - 1; z >= 0 && list[z].dep > h.arr; z--) if (list[z].arr > h.arr && list[z].arr !== Infinity) out.push({ by: list[z].i, held: h.i, st: h.st, k: h.k }); });
  }
  return out;
}

export function figures(w, plans, passes) {
  const count = {}, lines = {}, hold = { n: 0, minor: 0, major: 0, longMinor: 0, longMajor: 0 }; let km = 0, steps = {};
  for (const o of passes) { const k = `${plans[o.by].tr.cls}>${plans[o.held].tr.cls}`; count[k] = (count[k] ?? 0) + 1; const l = w.stations[o.st].line || 'coast'; lines[l] = (lines[l] ?? 0) + 1; }
  const lineKm = {};
  const running = new Int32Array(2880);
  for (const { tr, p } of plans) {
    steps[p.step ?? 0] = (steps[p.step ?? 0] ?? 0) + 1;
    for (const r of p.runs) km += r.run.metres / 1000;
    for (let k = 0; k < tr.nodes.length - 1; k++) { const a = tr.nodes[k].S, b = tr.nodes[k + 1].S, l = b.line || 'coast', m = w.graph[a.index].find(g => g[0] === b.index)?.[1] ?? 0; lineKm[l] = (lineKm[l] ?? 0) + m / 1000; }
    for (let m = Math.floor(p.stands[0].arr / 60); m <= p.stands.at(-1).arr / 60 && m < 2880; m++) running[m]++;
    for (const s of p.stands.slice(1, -1)) {
      const h = (s.dep - s.arr - tr.nodes[s.k].dwell) / 60; if (h < 1) continue; const major = tr.nodes[s.k].S.kind === 'major';
      hold.n++; hold[major ? 'major' : 'minor'] += h; if (h > 15 && !major) hold.longMinor++; if (h > 20 && major) hold.longMajor++;
    }
  }
  let peak = 0, when = 0; running.forEach((v, m) => { if (v > peak) { peak = v; when = m; } });
  // id -> [overtakes, is overtaken]
  const each = {}; for (const o of passes) { (each[plans[o.by].id] ??= [0, 0])[0]++; (each[plans[o.held].id] ??= [0, 0])[1]++; }
  const most = i => Object.entries(each).filter(e => e[1][i] >= 8).sort((a, b) => b[1][i] - a[1][i] || (a[0] < b[0] ? -1 : 1)).map(e => `${e[0]} ${e[1][i]}`).join(', ') || 'none';
  const data = { trains: Object.fromEntries(CLASSES.map(c => [c, plans.filter(x => x.tr.cls === c).length])), km: Math.round(km), peak, when, overtakes: passes.length, per_train: each, by_class: count, by_line: lines, stands: hold, ladder: steps };
  const text = [`trains ${CLASSES.map(c => `${c} ${data.trains[c]}`).join(', ')}; ${data.km} train-km; most at once ${peak} at ${String(Math.floor(when / 60) % 24).padStart(2, '0')}:${String(when % 60).padStart(2, '0')}`,
    `overtakes ${passes.length}: ${Object.entries(count).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k} ${v}`).join(', ')}`, `  by line: ${Object.entries(lines).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k} ${v} (${(v / (lineKm[k] || 1) * 1000).toFixed(1)} in 1,000 train-km)`).join(', ')}; all ${(passes.length / km * 1000).toFixed(1)}`,
    `  overtake eight or more: ${most(0)}; overtaken so often: ${most(1)}`,
    `booked waits ${hold.n}, ${((hold.minor + hold.major) / 60).toFixed(1)} h, ${Math.round(100 * hold.major / (hold.minor + hold.major || 1))} % at major stations; over 15 min at small ones ${hold.longMinor}, over 20 at major ones ${hold.longMajor}`,
    `placed at each step of the ladder ${JSON.stringify(steps)}`].join('\n');
  return { data, text };
}
