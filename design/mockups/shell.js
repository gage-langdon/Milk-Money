// Shared parts of the mockups: the frame with its nav, money text, and ranked lists.
const G = 10000, S = 100;

// Money as the game writes it: 1g 20s 5c, each unit in its coin colour.
function m(copper, sign) {
  const neg = copper < 0; copper = Math.abs(Math.round(copper));
  const g = Math.floor(copper / 10000), s = Math.floor(copper / 100) % 100, c = copper % 100;
  const out = [];
  if (g) out.push(`${g.toLocaleString('en-US')}<span class="u g">g</span>`);
  if (s) out.push(`${s}<span class="u s-c">s</span>`);
  if (!g && (c || !s)) out.push(`${c}<span class="u c">c</span>`);
  return `<span class="money">${sign ? (neg ? '−' : '+') : (neg ? '−' : '')}${out.join('')}</span>`;
}

const NAV = [
  ['overview', 'Overview', '#f2c14e', '#8a5a12'],
  ['value', 'Value', '#7fb3e8', '#1f3d6b'],
  ['where', 'Where it pays', '#9bd36b', '#2f5a16'],
  ['spending', 'Spending', '#d76b4a', '#5c1d10'],
  ['sellers', 'Best sellers', '#e9d6a0', '#7c5a2a'],
  null,
  ['sell', 'To sell', '#c9d3dc', '#5a6470', '23'],
  ['items', 'Items', '#b98a5a', '#4a2e16'],
  ['characters', 'Characters', '#b7a0e0', '#3e2a6b', '4'],
];

// page: the nav key that is on; title, sub: the page header; range: which chip is on.
function shell(page, title, sub, range, inner) {
  const nav = NAV.map(n => n ? `<div class="nav ${n[0] === page ? 'on' : ''}"><span class="ic" style="background:linear-gradient(160deg, ${n[2]}, ${n[3]})"></span>${n[1]}${n[4] ? `<span class="count">${n[4]}</span>` : ''}</div>`
    : '<div class="sep"></div>').join('');
  const chips = ['Day', 'Week', '30 days', 'All'].map(c => `<div class="chip ${c === range ? 'on' : ''}">${c}</div>`).join('');
  document.body.innerHTML = `<div class="window">
    <div class="titlebar"><span class="logo"></span><h1>Milk Money</h1><div class="buttons"><span>&#9881;</span><span class="close">&#10005;</span></div></div>
    <div class="side">
      <div class="group">Menu</div>${nav}
      <div class="scope"><div class="k">Showing</div>
        <div class="toggle"><span>This character</span><span class="on">All</span></div>
        <div class="realm"><span>US PvE Horde</span><small>4 characters</small></div></div>
    </div>
    <div class="page">
      <div class="head"><div><h2>${title}</h2><p>${sub}</p></div><div class="chips">${chips}</div></div>
      <div class="scroll"><div class="content">${inner}</div><div class="scrollbar"><div class="thumb"></div></div><div class="fade"></div></div>
    </div></div>`;
}

// rows: [name, value html, size for the bar, note]
function ranked(rows, color, more) {
  const top = Math.max(...rows.map(r => r[2]));
  return rows.map(([n, v, size, note], i) => `<div class="rank-row"><span class="i">${i + 1}</span><span class="n">${n}</span><span class="v">${v}${note ? `<small>${note}</small>` : ''}</span></div>
    <div class="rank-bar"><div style="width:${size / top * 100}%; background:${color}"></div></div>`).join('') + (more ? `<div class="more">${more}</div>` : '');
}

const icon = (a, b) => `<div class="icon" style="background:linear-gradient(160deg, ${a}, ${b})"></div>`;
