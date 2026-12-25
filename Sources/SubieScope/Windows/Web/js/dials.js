// The realistic dials: draws what DialFace in SSMKit describes (Bridge+Gauges.swift sends it), turns the
// needle, and the panel to choose a look in. The Mac app has the same in Views/DialView.swift.
import { useEffect, useState } from '../vendor/preact-htm.js';
import { request, send, useSlice } from './bridge.js';
import { html, cls, Checkbox, Popover, Select, ToolbarButton } from './ui.js';
import { ArcGauge } from './gauges.js';

const families = { michroma: 'Dial Michroma', jost: 'Dial Jost', saira: 'Dial Saira', barlow: 'Dial Barlow' };
const escape = text => String(text).replace(/[&<>"]/g, c => `&#${c.charCodeAt(0)};`);

let loading = null;
const textures = {};

/** The fonts and textures come from the app, once, the first time a dial is shown. */
function useAssets() {
  const [ready, setReady] = useState(Boolean(textures.carbon));
  useEffect(() => {
    if (ready) return;
    loading = loading || request('gauges.assets').then(async assets => {
      await Promise.all(Object.entries(families).map(([name, family]) => {
        if (!assets[name]) return null;
        const face = new FontFace(family, `url(${assets[name]})`);
        document.fonts.add(face);
        return face.load().catch(() => {});
      }));
      Object.assign(textures, assets);
    });
    let shown = true;
    loading.then(() => shown && setReady(true));
    return () => { shown = false; };
  }, []);
  return ready;
}

// The materials of the dials, once for all of them.
const stops = list => list.map(([color, offset, opacity = 1]) => `<stop offset="${offset}" stop-color="${color}" stop-opacity="${opacity}"/>`).join('');
const materials = () => `<defs>
  <linearGradient id="dial-satin" x1=".15" y1="0" x2=".85" y2="1">${stops([['#f4f3ee', 0], ['#b9b8b2', 0.3], ['#8b8a86', 0.55], ['#c9c8c3', 0.8], ['#77767a', 1]])}</linearGradient>
  <linearGradient id="dial-satinInner" x1=".15" y1="0" x2=".85" y2="1">${stops([['#5b5a5c', 0], ['#dddcd7', 1]])}</linearGradient>
  <linearGradient id="dial-bezel" x1=".2" y1="0" x2=".8" y2="1">${stops([['#4a4b4e', 0], ['#17181a', 0.35], ['#050506', 1]])}</linearGradient>
  <radialGradient id="dial-well">${stops([['#000', 0.78, 0], ['#000', 0.95, 0.45], ['#000', 1, 0.8]])}</radialGradient>
  <radialGradient id="dial-wellWhite">${stops([['#000', 0.82, 0], ['#000', 1, 0.42]])}</radialGradient>
  <radialGradient id="dial-hub" cx=".38" cy=".3" r=".6">${stops([['#55565a', 0], ['#1c1d1f', 0.5], ['#070708', 1]])}</radialGradient>
  <linearGradient id="dial-glass" gradientUnits="userSpaceOnUse" x1="60" y1="12" x2="120" y2="125">${stops([['#fff', 0, 0.2], ['#fff', 1, 0.02]])}</linearGradient>
  <pattern id="dial-carbon" patternUnits="userSpaceOnUse" width="200" height="200"><image href="${textures.carbon || ''}" width="200" height="200" preserveAspectRatio="xMidYMid slice"/></pattern>
</defs>`;

/** Put this on the page once wherever dials are: they refer to it. */
export function DialMaterials() {
  const ready = useAssets();
  return html`<svg class="dial-materials" aria-hidden="true" dangerouslySetInnerHTML=${{ __html: ready ? materials() : '' }}></svg>`;
}

const paint = name => !name ? 'none' : name[0] === '#' ? name : `url(#dial-${name})`;

function draw(item) {
  const look = `fill="${paint(item.fill)}"${item.opacity !== 1 ? ` opacity="${item.opacity}"` : ''}`
    + (item.stroke ? ` stroke="${item.stroke}" stroke-width="${item.width}"` : '');
  if (item.kind === 'circle') return `<circle cx="${item.x}" cy="${item.y}" r="${item.radius}" ${look}/>`;
  if (item.kind === 'path') return `<path d="${item.path}" ${look}/>`;
  return `<text transform="translate(${item.x} ${item.y})${item.skew ? ` skewX(${item.skew})` : ''}" font-family="${families[item.font]}" font-size="${item.size}" text-anchor="${item.anchor}" ${look}>${escape(item.text)}</text>`;
}

/** Everything that never moves is made into markup once for each face. */
const drawings = new WeakMap();
function drawing(face) {
  let made = drawings.get(face);
  if (!made) {
    const glow = face.glowRadius > 0 ? ` style="filter: drop-shadow(0 0 ${face.glowRadius * 0.7}px color-mix(in srgb, ${face.glowColor} ${Math.round(face.glowOpacity * 100)}%, transparent))"` : '';
    made = {
      plain: face.items.filter(item => !item.lit).map(draw).join(''),
      lit: `<g${glow}>${face.items.filter(item => item.lit).map(draw).join('')}</g>`,
      boss: face.boss.map(draw).join(''), needle: face.needle.map(draw).join(''), top: face.top.map(draw).join(''),
    };
    drawings.set(face, made);
  }
  return made;
}

const place = (dial, value) => value === null || value === undefined ? 0 : Math.min(1, Math.max(0, (value - dial.low) / (dial.high - dial.low)));

function arcPath(face, radius, share) {
  const at = degrees => { const a = degrees * Math.PI / 180; return `${(100 + Math.cos(a) * radius).toFixed(2)} ${(100 + Math.sin(a) * radius).toFixed(2)}`; };
  return `M${at(face.start)}A${radius} ${radius} 0 ${face.sweep * share > 180 ? 1 : 0} 1 ${at(face.start + face.sweep * share)}`;
}

/** Whether the dial's warning lamp is on: in the red zone, or knock and a dropped IAM. */
export const dialWarns = (dial, gauge) => gauge.value !== null && ((dial.redFrom !== null && dial.redFrom !== undefined && gauge.value >= dial.redFrom) || gauge.tint === 'red' || gauge.tint === 'orange');

/**
 * One dial. `dial` is a drawing from the app, `gauge` the live numbers (value, text, peakLow, peakHigh, tint).
 * `sweeps` goes up when the needle should run to the end and back.
 */
export function Dial({ dial, gauge, peaks, sweeps = 0 }) {
  const [run, setRun] = useState(null);
  const [first] = useState(sweeps);
  useEffect(() => {
    if (sweeps === first || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    setRun('up');
    const back = setTimeout(() => setRun('down'), 800), done = setTimeout(() => setRun(null), 1500);
    return () => { clearTimeout(back); clearTimeout(done); };
  }, [sweeps]);
  const { face } = dial, art = drawing(face), { readout, arc } = face;
  const share = run === 'up' ? 1 : place(dial, gauge.value);
  const warns = dialWarns(dial, gauge);
  const turn = part => ({ transform: `rotate(${face.start + face.sweep * part}deg)` });
  const size = Math.min(readout.size, readout.room / (Math.max(gauge.text.length, 1) * 0.45));
  const mark = (value, low) => value !== null && value !== undefined && html`<path d=${face.peak} fill=${face.peakColor} opacity=${low ? 0.45 : 1} class="dial-turn still" style=${turn(place(dial, value))} />`;
  const length = arc && arc.radius * face.sweep * Math.PI / 180;
  return html`<svg class=${cls('dial', run)} viewBox="0 0 200 200">
    <g dangerouslySetInnerHTML=${{ __html: art.plain + art.lit }}></g>
    ${arc && html`
      <path d=${arcPath(face, arc.radius, 1)} fill="none" stroke=${arc.track} stroke-width=${arc.width} stroke-dasharray=${`${arc.block} ${arc.gap}`} />
      <path d=${arcPath(face, arc.radius, Math.max(share, 0.0005))} fill="none" stroke=${warns ? arc.redColor : arc.color} stroke-width=${arc.width}
        stroke-dasharray=${`${arc.block} ${arc.gap}`} opacity=${share * length > 0.5 ? 1 : 0} />`}
    ${face.lamp && html`
      <circle cx=${face.lamp.x} cy=${face.lamp.y} r="4.6" fill="#3a0d10" />
      ${warns && html`<circle cx=${face.lamp.x} cy=${face.lamp.y} r="10" fill="#ff1838" opacity=".28" /><circle cx=${face.lamp.x} cy=${face.lamp.y} r="4.8" fill="#ff2748" />`}`}
    <text x=${readout.x} y=${readout.y} font-family="Dial Barlow" font-size=${size} text-anchor=${readout.anchor} fill=${readout.color} class="dial-readout">${gauge.text}</text>
    ${peaks && html`${mark(gauge.peakLow, true)}${mark(gauge.peakHigh, false)}`}
    ${face.needle.length > 0 && html`
      <g transform="translate(0.8 1.5)"><path d=${face.needleShadow} fill="#000" opacity=".4" class="dial-turn" style=${turn(share)} /></g>
      <g dangerouslySetInnerHTML=${{ __html: art.boss }}></g>
      <g class="dial-turn" style=${turn(share)} dangerouslySetInnerHTML=${{ __html: art.needle }}></g>
      <g dangerouslySetInnerHTML=${{ __html: art.top }}></g>`}
  </svg>`;
}

/** What a part of the page needs to take on the look: the class, and the colours as CSS variables. */
export function useGaugePanel() {
  const looks = useSlice('gauges.looks');
  const ready = useAssets();
  if (!looks || looks.material === 'none') return { looks, realistic: false, class: '', style: {} };
  const style = { '--dial-print': looks.print, '--dial-fill': looks.fill };
  if (ready && textures[looks.material]) style['--dial-texture'] = `url(${textures[looks.material]})`;
  return { looks, realistic: true, class: cls('gauge-panel', looks.material, { night: looks.options.night }), style };
}

/** The row of lights that says when to shift. */
export function ShiftLights() {
  const lights = useSlice('gauges.shiftLights');
  if (!lights) return null;
  return html`<div class="shift-lights" role="img" aria-label=${`Shift lights, ${lights.lit} of ${lights.colors.length} on`}>
    ${lights.colors.map((color, i) => html`<i key=${i} class=${cls({ on: i < lights.lit })} style=${{ '--light': color }}></i>`)}
  </div>`;
}

const set = (name, value) => send('gauges.set', { name, ...value });
const example = { value: 6200, text: '6200', low: 0, high: 8000, peakLow: null, peakHigh: null, tint: 'accent' };

function Swatches({ label, choices, value, name }) {
  return html`<div class="look-row"><span class="look-label">${label}</span>
    ${choices.map(choice => html`<button key=${choice.value} class=${cls('look-swatch', { selected: choice.value === value })} title=${choice.label} aria-label=${choice.label}
      aria-pressed=${choice.value === value} onClick=${() => set(name, { value: choice.value })}><i style=${choice.color ? { background: choice.color } : {}}></i></button>`)}
  </div>`;
}

/** Choosing how the gauges look: the examples show a real dial, so what is picked is what the dashboard gets. */
export function GaugeLookChooser() {
  const looks = useSlice('gauges.looks');
  if (!looks) return null;
  const { options } = looks, classic = options.look === 'classic';
  return html`<div class="look-chooser">
    <${DialMaterials} />
    <div class="look-grid">
      ${looks.looks.map(look => html`<button key=${look.value} class=${cls('look-card', { selected: look.value === options.look })} aria-pressed=${look.value === options.look}
          onClick=${() => set('look', { value: look.value })}>
        <div class="look-dial">${look.dial ? html`<${Dial} dial=${look.dial} gauge=${example} />` : html`<${ArcGauge} gauge=${example} units="rpm" />`}</div>
        <span>${look.label}</span>
      </button>`)}
    </div>
    ${!classic && html`
      <${Swatches} label="Lighting" name="light" choices=${looks.lights} value=${options.light} />
      ${options.look !== 'race' && html`<${Swatches} label="Needle" name="needle" choices=${looks.needles} value=${options.needle} />`}
      <${Checkbox} checked=${options.night} onChange=${on => set('night', { on })}>Night: darker, with a stronger glow<//>
      <${Checkbox} checked=${options.peaks} onChange=${on => set('peaks', { on })}>Marks at the highest and lowest value<//>
      <${Checkbox} checked=${options.sweep} onChange=${on => set('sweep', { on })}>Needles sweep once when the car connects<//>`}
    <${Checkbox} checked=${options.shiftLights} onChange=${on => set('shiftLights', { on })}>Shift lights above the gauges<//>
    <div class="look-row"><span class="look-label">Red line</span>
      <${Select} value=${String(options.redline)} options=${looks.redlines.map(rpm => ({ value: String(rpm), label: rpm + ' rpm' }))} onChange=${value => set('redline', { value })} />
    </div>
    <div class="caption secondary">Set the red line to where your own engine's red zone starts. It moves the red part of the dial, the warning lamp and the shift lights.</div>
  </div>`;
}

/** The toolbar's button with the chooser under it. */
export function GaugeLookButton() {
  const [anchor, setAnchor] = useState(null);
  return html`<${ToolbarButton} icon="palette" title="Choose how the gauges look" onClick=${event => setAnchor(event.currentTarget)} />
    ${anchor && html`<${Popover} anchor=${anchor} align="end" class="look-popover" onClose=${() => setAnchor(null)}><${GaugeLookChooser} /><//>`}`;
}
