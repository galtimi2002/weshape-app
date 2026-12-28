// The map behind the home screen: MapLibre GL JS with the OpenFreeMap
// "positron" base map, our resource layer (solar picture or wind tiles) on top
// of the land, and a pin.
//
// Flutter talks to it through window.WeShapeMap (lib/features/home/map/
// map_bridge_web.dart). Everything the app asks for before the map has loaded
// is remembered and applied once it has, so callers never wait on it.
(function () {
  'use strict';
  // Must match _bridgeVersion in map_bridge_web.dart. A newer copy replaces an older one
  // (after a hot restart the page still holds the previous script).
  var VERSION = 33;
  if (window.WeShapeMap && window.WeShapeMap.version === VERSION) return;
  if (window.WeShapeMap && window.WeShapeMap.destroy) {
    try { window.WeShapeMap.destroy(); } catch (e) { /* already gone */ }
  }

  var MAPLIBRE_VERSION = '4.7.1';
  var STYLE_URL = 'https://tiles.openfreemap.org/styles/positron';
  var PAINT = ['background-color', 'fill-color', 'fill-outline-color', 'fill-opacity', 'line-color', 'text-color',
    'text-halo-color', 'fill-extrusion-color', 'circle-color', 'circle-stroke-color', 'raster-opacity'];

  // The dark look, set per kind of layer (an automatic inversion turned land black and sea grey).
  var DARK = {
    background: '#141B26',
    water: '#122A42',
    waterLine: '#1D3D5E',
    green: '#17202C',
    landuse: '#18212E',
    building: '#1C2635',
    road: 'rgba(190,205,225,0.30)',
    roadMinor: 'rgba(190,205,225,0.16)',
    rail: 'rgba(190,205,225,0.22)',
    border: '#4C5D78',
    text: '#8F9AAC',
    textStrong: '#B8C2D1',
    halo: '#121924'
  };

  // In the light look only the water changes: positron's grey water read as a road.
  var LIGHT = {
    water: '#BCD5E8',
    waterLine: '#9FC3DE'
  };

  function isWaterLayer(id) {
    return /water|ocean|sea|lake|river|dam/.test(id);
  }

  function lightPaint(l, p) {
    if (!isWaterLayer(l.id)) return undefined;
    if (l.type === 'fill' && (p === 'fill-color' || p === 'fill-outline-color')) return LIGHT.water;
    if (l.type === 'line' && p === 'line-color') return LIGHT.waterLine;
    return undefined;
  }

  function darkPaint(l, p) {
    var id = l.id;
    var isWater = isWaterLayer(id);
    if (p === 'raster-opacity') return 0.12;
    if (p === 'background-color') return DARK.background;
    if (p === 'text-color') return /country|state|city|capital/.test(id) ? DARK.textStrong : DARK.text;
    if (p === 'text-halo-color') return DARK.halo;
    if (p === 'fill-opacity') return undefined; // keep
    if (l.type === 'fill' || l.type === 'fill-extrusion') {
      if (isWater) return DARK.water;
      if (/building/.test(id)) return DARK.building;
      if (/park|wood|forest|grass|landcover|glacier|ice|sand|wetland/.test(id)) return DARK.green;
      return DARK.landuse;
    }
    if (l.type === 'line') {
      if (isWater) return DARK.waterLine;
      if (/boundary|admin/.test(id)) return DARK.border;
      if (/rail/.test(id)) return DARK.rail;
      if (/minor|service|path|track|street|link/.test(id)) return DARK.roadMinor;
      return DARK.road;
    }
    if (l.type === 'circle') return DARK.text;
    return undefined;
  }

  var map = null;
  var loaded = false;
  var container = null; // the element Flutter gave us
  var mapDiv = null;    // MapLibre draws here
  var shield = null;    // holds the blockers above the map
  var resizeObserver = null;
  var original = null; // positron's own paint colours, to restore the light look
  var labelFields = null; // positron's own label expressions
  var marker = null;
  var pending = [];
  function log() {
    var args = Array.prototype.slice.call(arguments);
    args.unshift('[WeShapeMap]');
    console.log.apply(console, args);
  }
  log('bridge script loaded');

  var state = { dark: false, language: 'en', overlay: null, overlayKey: null, overlayKind: null, overlayToken: 0,
    attribution: '', attributionBottom: 0, attributionWidth: 0, interactive: true, onClick: null, onError: null };
  var attributionControl = null;

  // ---------------------------------------------------------------- loading

  var libraryPromise = null;
  function loadLibrary() {
    if (window.maplibregl) return Promise.resolve();
    if (libraryPromise) return libraryPromise;
    libraryPromise = new Promise(function (resolve, reject) {
      var base = 'https://unpkg.com/maplibre-gl@' + MAPLIBRE_VERSION + '/dist/';
      var css = document.createElement('link');
      css.rel = 'stylesheet';
      css.href = base + 'maplibre-gl.css';
      document.head.appendChild(css);
      var script = document.createElement('script');
      script.src = base + 'maplibre-gl.js';
      script.onload = function () { resolve(); };
      script.onerror = function () { libraryPromise = null; reject(new Error('maplibre-gl did not load')); };
      document.head.appendChild(script);
    });
    return libraryPromise;
  }

  // Flutter creates the element before it is in the page; wait until it has a size.
  function whenSized(el) {
    return new Promise(function (resolve) {
      var started = Date.now(), reported = false;
      (function check() {
        if (el.isConnected && el.clientWidth > 0 && el.clientHeight > 0) { resolve(); return; }
        if (!reported && Date.now() - started > 2000) {
          reported = true;
          var chain = [], n = el;
          for (var i = 0; n && i < 8; i++) {
            var r = n.getBoundingClientRect ? n.getBoundingClientRect() : null;
            chain.push((n.tagName || n.nodeName) + (r ? ' ' + Math.round(r.width) + 'x' + Math.round(r.height) : '') +
              (n.style && n.style.cssText ? ' {' + n.style.cssText + '}' : ''));
            n = n.parentNode || n.host;
          }
          console.warn('[WeShapeMap] container not ready after 2s: connected=' + el.isConnected +
            ' size=' + el.clientWidth + 'x' + el.clientHeight + '\n' + chain.join('\n  < '));
        }
        requestAnimationFrame(check);
      })();
    });
  }

  function whenLoaded(fn) {
    if (loaded) fn(); else pending.push(fn);
  }

  // ---------------------------------------------------------------- dark look

  var probe = document.createElement('canvas').getContext('2d');
  function parseColor(s) {
    if (typeof s !== 'string') return null;
    probe.fillStyle = '#010203';
    probe.fillStyle = s;
    var v = probe.fillStyle;
    if (v === '#010203' && s.trim().toLowerCase() !== '#010203') return null;
    if (v.charAt(0) === '#') return [parseInt(v.slice(1, 3), 16), parseInt(v.slice(3, 5), 16), parseInt(v.slice(5, 7), 16), 1];
    var m = v.match(/[\d.]+/g).map(Number);
    return [m[0], m[1], m[2], m.length > 3 ? m[3] : 1];
  }

  // Lightness flipped, greys tinted towards the app's navy, colours softened.
  function toDark(s) {
    var c = parseColor(s);
    if (!c) return s;
    var r = c[0] / 255, g = c[1] / 255, b = c[2] / 255;
    var mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2, h = 0, sat = 0;
    if (mx !== mn) {
      var d = mx - mn;
      sat = l > .5 ? d / (2 - mx - mn) : d / (mx + mn);
      h = mx === r ? ((g - b) / d + (g < b ? 6 : 0)) : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
      h *= 60;
    }
    var nl = .075 + .78 * (1 - l);
    if (sat < .25) { h = 216; sat = Math.max(sat, .22); } else { sat *= .7; }
    return 'hsla(' + h.toFixed(0) + ',' + (sat * 100).toFixed(0) + '%,' + (nl * 100).toFixed(1) + '%,' + c[3] + ')';
  }

  function deep(v, f) {
    if (Array.isArray(v)) return v.map(function (x) { return deep(x, f); });
    return typeof v === 'string' ? f(v) : v;
  }

  function applyColors() {
    var layers = map.getStyle().layers;
    if (!original) {
      original = {};
      layers.forEach(function (l) {
        if (l.id.indexOf('ws-') === 0) return;
        PAINT.forEach(function (p) {
          // Only properties of the layer's own kind; asking a background layer
          // for its fill colour throws.
          var kind = p.indexOf('text-') === 0 ? 'symbol' : p.split('-')[0];
          if (kind !== l.type.split('-')[0]) return;
          try {
            var v = map.getPaintProperty(l.id, p);
            if (v !== undefined) original[l.id + '|' + p] = v;
          } catch (e) { /* not a property of this layer */ }
        });
      });
    }
    var byId = {};
    layers.forEach(function (l) { byId[l.id] = l; });
    Object.keys(original).forEach(function (key) {
      var parts = key.split('|'), v = original[key], l = byId[parts[0]];
      var value = v;
      if (l) {
        var d = state.dark ? darkPaint(l, parts[1]) : lightPaint(l, parts[1]);
        value = d === undefined ? v : d;
      }
      try { map.setPaintProperty(parts[0], parts[1], value); } catch (e) { /* layer gone */ }
    });
    if (map.getLayer('ws-border')) map.setPaintProperty('ws-border', 'line-color', state.dark ? '#9DB8E6' : '#1E3A6E');
    if (map.getLayer('ws-lakes')) map.setPaintProperty('ws-lakes', 'fill-color', lakeColor());
    applyOverlayOpacity();
    applyBuildingColors();
  }

  // The data credits are always shown in full: no "i" button to open them (and so no
  // "Toggle attribution" tooltip). In the dark look they turn dark too.
  function newAttribution() {
    // The address search's credit (Geoapify's free plan asks for it), always shown.
    var search = 'Search: <a href="https://www.geoapify.com/" target="_blank" rel="noopener">Powered by Geoapify</a>';
    return new maplibregl.AttributionControl({ compact: false,
      customAttribution: state.attribution ? [state.attribution, search] : search });
  }

  function addAttributionStyle() {
    if (document.getElementById('ws-attrib-style')) return;
    var st = document.createElement('style');
    st.id = 'ws-attrib-style';
    st.textContent =
      '.ws-map .maplibregl-ctrl-attrib{font-size:11px;line-height:1.4;max-width:min(560px,calc(100vw - 24px));}' +
      '.ws-map.ws-dark .maplibregl-ctrl-attrib{background:rgba(22,27,38,.82);color:#D5DBE6;}' +
      '.ws-map.ws-dark .maplibregl-ctrl-attrib a{color:#9DB8E6;}';
    document.head.appendChild(st);
  }

  /** Where the credits sit: lifted by attributionBottom, at most attributionWidth wide (0: no limit). */
  function placeAttribution() {
    if (!container) return;
    var corner = container.querySelector('.maplibregl-ctrl-bottom-left');
    if (corner) corner.style.bottom = state.attributionBottom + 'px';
    var attrib = container.querySelector('.maplibregl-ctrl-attrib');
    if (attrib) attrib.style.maxWidth = state.attributionWidth > 0 ? state.attributionWidth + 'px' : '';
  }

  function applyAttributionLook() {
    if (!container) return;
    container.classList.add('ws-map');
    container.classList.toggle('ws-dark', !!state.dark);
  }

  // ---------------------------------------------------------------- drawing

  function applyDrawing() {
    var d = state.drawing;
    var data = d ? d.geojson : { type: 'FeatureCollection', features: [] };
    var color = (d && d.color) || '#2E9D5B';
    var source = map.getSource('ws-drawing');
    if (source) {
      source.setData(data);
    } else {
      map.addSource('ws-drawing', { type: 'geojson', data: data });
      map.addLayer({ id: 'ws-drawing-fill', type: 'fill', source: 'ws-drawing',
        filter: ['all', ['==', ['geometry-type'], 'Polygon'], ['!', ['has', 'home']]],
        paint: { 'fill-color': color, 'fill-opacity': 0.25 } });
      // A building the person drew stands up as tall as it is, in the colour of their own (2026-12-04).
      map.addLayer({ id: 'ws-drawing-home', type: 'fill-extrusion', source: 'ws-drawing',
        filter: ['all', ['==', ['geometry-type'], 'Polygon'], ['has', 'home']],
        paint: { 'fill-extrusion-color': '#2F6FED', 'fill-extrusion-height': ['coalesce', ['get', 'height'], 3],
          'fill-extrusion-opacity': 0.85, 'fill-extrusion-vertical-gradient': true } });
      map.addLayer({ id: 'ws-drawing-line', type: 'line', source: 'ws-drawing',
        filter: ['all', ['in', ['geometry-type'], ['literal', ['Polygon', 'LineString']]], ['!', ['has', 'measure']]],
        paint: { 'line-color': color, 'line-width': 2.5, 'line-dasharray': [2, 1.5] } });
      map.addLayer({ id: 'ws-drawing-corner', type: 'circle', source: 'ws-drawing',
        filter: ['all', ['==', ['geometry-type'], 'Point'], ['!', ['has', 'label']]],
        paint: { 'circle-radius': 5, 'circle-color': '#FFFFFF', 'circle-stroke-width': 2.5, 'circle-stroke-color': color } });
      // A drawn building's gaps to what is nearest, and lengths written on the map (2026-12-04).
      map.addLayer({ id: 'ws-drawing-measure', type: 'line', source: 'ws-drawing',
        filter: ['has', 'measure'],
        paint: { 'line-color': '#1E2A3A', 'line-width': 1.5 } });
      map.addLayer({ id: 'ws-drawing-label', type: 'symbol', source: 'ws-drawing',
        filter: ['all', ['==', ['geometry-type'], 'Point'], ['has', 'label']],
        layout: { 'text-field': ['get', 'label'], 'text-font': ['Noto Sans Bold'], 'text-size': 12,
          'text-allow-overlap': true },
        paint: { 'text-color': '#1E2A3A', 'text-halo-color': '#FFFFFF', 'text-halo-width': 1.8 } });
    }
    ['ws-drawing-fill', 'ws-drawing-home', 'ws-drawing-line', 'ws-drawing-corner', 'ws-drawing-measure', 'ws-drawing-label']
      .forEach(function (id) { if (map.getLayer(id)) map.moveLayer(id); });
    map.setPaintProperty('ws-drawing-fill', 'fill-color', color);
    map.setPaintProperty('ws-drawing-line', 'line-color', color);
    map.setPaintProperty('ws-drawing-corner', 'circle-stroke-color', color);
    map.setPaintProperty('ws-drawing-home', 'fill-extrusion-color', (state.buildings && state.buildings.color) || '#2F6FED');
  }

  // A rectangle drawn by pressing on the map and dragging to the opposite corner. The map
  // does not move meanwhile; letting go reports the four corners as [[lat, lon], ...].
  var drag = null;

  // The rectangle lies on the ground, as the buildings do: the map is tilted, so a rectangle on
  // the screen would be a trapezium on the ground. Its sides run along the screen's across and up
  // directions as they lie on the ground (the map's bearing), from where the press started to
  // where the pointer is (Gál Timea, 2026-12-04).
  function drawRing(a, b) {
    var A = map.unproject(a), B = map.unproject(b);
    var M = 111195, k = Math.cos(A.lat * Math.PI / 180);
    var bx = (B.lng - A.lng) * M * k, by = (B.lat - A.lat) * M;
    var br = map.getBearing() * Math.PI / 180;
    var ex = Math.cos(br), ey = -Math.sin(br);
    var nx = Math.sin(br), ny = Math.cos(br);
    var de = bx * ex + by * ey, dn = bx * nx + by * ny;
    return [[0, 0], [de * ex, de * ey], [de * ex + dn * nx, de * ey + dn * ny], [dn * nx, dn * ny]].map(function (p) {
      return [A.lng + p[0] / (M * k), A.lat + p[1] / M];
    });
  }

  // A line from where the press started to where the pointer is: [[lon, lat], [lon, lat]].
  function drawLine(a, b) {
    return [a, b].map(function (p) {
      var ll = map.unproject(p);
      return [ll.lng, ll.lat];
    });
  }

  function showLine(ends) {
    var color = (state.drawing && state.drawing.color) || '#2E9D5B';
    var features = [{ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: ends } }]
      .concat(ends.map(function (c) { return { type: 'Feature', properties: {}, geometry: { type: 'Point', coordinates: c } }; }));
    state.drawing = { geojson: { type: 'FeatureCollection', features: features }, color: color };
    applyDrawing();
  }

  // Their own building stands up while it is drawn (state.drawSolid metres), seen from the side
  // as the map's buildings are, not only once it is done; with state.drawKeep the parts drawn
  // before stay while a new one is drawn (Gál Timea, 2026-12-04).
  function showRing(ring) {
    var color = (state.drawing && state.drawing.color) || '#2E9D5B';
    var props = state.drawSolid > 0 ? { home: true, height: state.drawSolid } : {};
    var kept = (state.drawKeep && drag && drag.before) || [];
    var features = kept.concat([{ type: 'Feature', properties: props, geometry: { type: 'Polygon', coordinates: [ring.concat([ring[0]])] } }])
      .concat(ring.map(function (c) { return { type: 'Feature', properties: {}, geometry: { type: 'Point', coordinates: c } }; }));
    state.drawing = { geojson: { type: 'FeatureCollection', features: features }, color: color };
    applyDrawing();
  }

  // The pointer, in pixels of the map's canvas, from a mouse or touch event anywhere on the
  // page: once a drag has started, it is followed even over Flutter's panels or outside.
  function canvasPoint(ev) {
    var r = map.getCanvas().getBoundingClientRect();
    var t = (ev.touches && ev.touches[0]) || (ev.changedTouches && ev.changedTouches[0]) || ev;
    return [t.clientX - r.left, t.clientY - r.top];
  }

  function drawStart(e) {
    if (!state.drawMode || !state.interactive || drag) return;
    var touches = e.originalEvent && e.originalEvent.touches;
    if (touches && touches.length > 1) return;
    if (e.preventDefault) e.preventDefault();
    if (e.originalEvent && e.originalEvent.cancelable) e.originalEvent.preventDefault();
    var p = canvasPoint(e.originalEvent);
    var was = state.drawing && state.drawing.geojson && state.drawing.geojson.features;
    drag = { start: p, last: p, before: (was || []).filter(function (f) {
      return f.properties && f.properties.home;
    }) };
    window.addEventListener('mousemove', drawMove, true);
    window.addEventListener('touchmove', drawMove, { capture: true, passive: false });
    window.addEventListener('mouseup', drawEnd, true);
    window.addEventListener('touchend', drawEnd, true);
    window.addEventListener('touchcancel', drawEnd, true);
  }

  function drawMove(ev) {
    if (!drag) return;
    if (ev.cancelable) ev.preventDefault();
    ev.stopPropagation();
    drag.last = canvasPoint(ev);
    if (state.drawLine) showLine(drawLine(drag.start, drag.last)); else showRing(drawRing(drag.start, drag.last));
  }

  function drawEnd(ev) {
    window.removeEventListener('mousemove', drawMove, true);
    window.removeEventListener('touchmove', drawMove, { capture: true });
    window.removeEventListener('mouseup', drawEnd, true);
    window.removeEventListener('touchend', drawEnd, true);
    window.removeEventListener('touchcancel', drawEnd, true);
    if (!drag) return;
    var d = drag;
    drag = null;
    state.drawnAt = Date.now();
    if (ev && ev.type === 'mouseup') d.last = canvasPoint(ev);
    if (state.drawLine) {
      // A press without a drag draws nothing.
      if (Math.hypot(d.last[0] - d.start[0], d.last[1] - d.start[1]) < 6) return;
      var ends = drawLine(d.start, d.last);
      if (state.onDraw) state.onDraw(JSON.stringify(ends.map(function (c) { return [c[1], c[0]]; })));
      return;
    }
    // A press without a drag draws nothing.
    if (Math.abs(d.last[0] - d.start[0]) < 6 || Math.abs(d.last[1] - d.start[1]) < 6) return;
    var ring = drawRing(d.start, d.last);
    if (state.onDraw) state.onDraw(JSON.stringify(ring.map(function (c) { return [c[1], c[0]]; })));
  }

  // ---------------------------------------------------------------- the plot

  // The person's plot: an outline whose corners can be dragged while it is editable; the dot in
  // the middle of a side pulls out a new corner. state.plot: {ring: [[lon, lat], ...], color,
  // editable} or null. Letting go reports the corners as [[lat, lon], ...].
  var plotDrag = null;

  function plotData() {
    var p = state.plot;
    var f = [];
    if (p && p.ring.length >= 3) {
      var ring = p.ring;
      f.push({ type: 'Feature', properties: {}, geometry: { type: 'Polygon', coordinates: [ring.concat([ring[0]])] } });
      if (p.editable) {
        ring.forEach(function (c, i) {
          var d = ring[(i + 1) % ring.length];
          f.push({ type: 'Feature', properties: { mid: i }, geometry: { type: 'Point', coordinates: [(c[0] + d[0]) / 2, (c[1] + d[1]) / 2] } });
        });
        ring.forEach(function (c, i) {
          f.push({ type: 'Feature', properties: { corner: i }, geometry: { type: 'Point', coordinates: c } });
        });
      }
    }
    return { type: 'FeatureCollection', features: f };
  }

  function applyPlot() {
    var color = (state.plot && state.plot.color) || '#2E9D5B';
    var source = map.getSource('ws-plot');
    if (source) {
      source.setData(plotData());
    } else {
      map.addSource('ws-plot', { type: 'geojson', data: plotData() });
      map.addLayer({ id: 'ws-plot-fill', type: 'fill', source: 'ws-plot',
        filter: ['==', ['geometry-type'], 'Polygon'], paint: { 'fill-color': color, 'fill-opacity': 0.14 } });
      map.addLayer({ id: 'ws-plot-line', type: 'line', source: 'ws-plot',
        filter: ['==', ['geometry-type'], 'Polygon'], paint: { 'line-color': color, 'line-width': 3 } });
      map.addLayer({ id: 'ws-plot-mid', type: 'circle', source: 'ws-plot', filter: ['has', 'mid'],
        paint: { 'circle-radius': 5, 'circle-color': color, 'circle-opacity': 0.55, 'circle-stroke-width': 1.5, 'circle-stroke-color': '#FFFFFF' } });
      map.addLayer({ id: 'ws-plot-corner', type: 'circle', source: 'ws-plot', filter: ['has', 'corner'],
        paint: { 'circle-radius': 8, 'circle-color': '#FFFFFF', 'circle-stroke-width': 3, 'circle-stroke-color': color } });
    }
    ['ws-plot-fill', 'ws-plot-line', 'ws-plot-mid', 'ws-plot-corner'].forEach(function (id) { map.moveLayer(id); });
    // The outline under the buildings, its handles over everything.
    if (map.getLayer('ws-buildings-fill')) {
      map.moveLayer('ws-plot-fill', 'ws-buildings-fill');
      map.moveLayer('ws-plot-line', 'ws-buildings-fill');
    }
    map.setPaintProperty('ws-plot-fill', 'fill-color', color);
    map.setPaintProperty('ws-plot-line', 'line-color', color);
    map.setPaintProperty('ws-plot-mid', 'circle-color', color);
    map.setPaintProperty('ws-plot-corner', 'circle-stroke-color', color);
  }

  // The handle under a point of the canvas, with some room for a finger.
  function plotHandleAt(point, room) {
    if (!state.plot || !state.plot.editable || !map.getLayer('ws-plot-corner')) return null;
    var box = [[point.x - room, point.y - room], [point.x + room, point.y + room]];
    var hit = map.queryRenderedFeatures(box, { layers: ['ws-plot-corner'] });
    if (hit.length) return { corner: Number(hit[0].properties.corner) };
    hit = map.queryRenderedFeatures(box, { layers: ['ws-plot-mid'] });
    if (hit.length) return { mid: Number(hit[0].properties.mid) };
    return null;
  }

  function plotStart(e) {
    if (!state.interactive || plotDrag || drag) return false;
    var touches = e.originalEvent && e.originalEvent.touches;
    if (touches && touches.length > 1) return false;
    var handle = plotHandleAt(e.point, touches ? 18 : 10);
    if (!handle) return false;
    if (e.preventDefault) e.preventDefault();
    if (e.originalEvent && e.originalEvent.cancelable) e.originalEvent.preventDefault();
    var index = handle.corner;
    if (handle.mid !== undefined) {
      // A new corner in the middle of that side.
      var ring = state.plot.ring, a = ring[handle.mid], b = ring[(handle.mid + 1) % ring.length];
      index = handle.mid + 1;
      ring.splice(index, 0, [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]);
    }
    plotDrag = { index: index };
    map.dragPan.disable();
    window.addEventListener('mousemove', plotMove, true);
    window.addEventListener('touchmove', plotMove, { capture: true, passive: false });
    window.addEventListener('mouseup', plotEnd, true);
    window.addEventListener('touchend', plotEnd, true);
    window.addEventListener('touchcancel', plotEnd, true);
    return true;
  }

  function plotMove(ev) {
    if (!plotDrag || !state.plot) return;
    if (ev.cancelable) ev.preventDefault();
    ev.stopPropagation();
    var ll = map.unproject(canvasPoint(ev));
    state.plot.ring[plotDrag.index] = [ll.lng, ll.lat];
    applyPlot();
  }

  function plotEnd() {
    window.removeEventListener('mousemove', plotMove, true);
    window.removeEventListener('touchmove', plotMove, { capture: true });
    window.removeEventListener('mouseup', plotEnd, true);
    window.removeEventListener('touchend', plotEnd, true);
    window.removeEventListener('touchcancel', plotEnd, true);
    if (!plotDrag) return;
    plotDrag = null;
    state.drawnAt = Date.now();
    if (!state.drawMode) map.dragPan.enable();
    if (state.plot && state.onPlot) {
      state.onPlot(JSON.stringify(state.plot.ring.map(function (c) { return [c[1], c[0]]; })));
    }
  }

  // ---------------------------------------------------------------- building outlines

  // The building picked for the assessment (accent) and the ones around it (grey), on top of
  // everything. state.buildings: {geojson, color} or null.
  function buildingGrey() { return state.dark ? '#B8C2D1' : '#4A5568'; }

  function applyBuildingColors() {
    if (!map || !map.getLayer('ws-buildings-fill')) return;
    var b = state.buildings, accent = (b && b.color) || '#2F6FED';
    map.setPaintProperty('ws-buildings-fill', 'fill-color', ['case', ['==', ['get', 'main'], 1], accent, buildingGrey()]);
    map.setPaintProperty('ws-buildings-line', 'line-color',
      ['case', ['any', ['==', ['get', 'main'], 1], ['==', ['get', 'sel'], 1]], accent, buildingGrey()]);
    map.setPaintProperty('ws-buildings-place', 'circle-stroke-color', accent);
    map.setPaintProperty('ws-buildings-3d', 'fill-extrusion-color',
      ['case', ['has', 'col'], ['get', 'col'], ['==', ['get', 'main'], 1], accent, ['==', ['get', 'sel'], 1], '#7FA6F2',
        state.dark ? '#8A95A8' : '#C9CFD8']);
  }

  // A small up-and-down arrow drawn before each height on the map: it says "how tall".
  function addHeightArrow() {
    if (map.hasImage('ws-height')) return;
    var r = 2, w = 10 * r, h = 16 * r, c = document.createElement('canvas');
    c.width = w; c.height = h;
    var g = c.getContext('2d');
    function arrow(stroke, width) {
      g.strokeStyle = stroke; g.lineWidth = width; g.lineCap = 'round'; g.lineJoin = 'round';
      g.beginPath();
      g.moveTo(w / 2, 2 * r); g.lineTo(w / 2, h - 2 * r);
      g.moveTo(2 * r, 5 * r); g.lineTo(w / 2, 2 * r); g.lineTo(w - 2 * r, 5 * r);
      g.moveTo(2 * r, h - 5 * r); g.lineTo(w / 2, h - 2 * r); g.lineTo(w - 2 * r, h - 5 * r);
      g.stroke();
    }
    arrow('#FFFFFF', 4.5 * r);
    arrow('#1E2A3A', 1.8 * r);
    map.addImage('ws-height', g.getImageData(0, 0, w, h), { pixelRatio: r });
  }

  // A small tree drawn before a tree's number on the map.
  function addTreeIcon() {
    if (map.hasImage('ws-tree')) return;
    var r = 2, w = 14 * r, h = 16 * r, c = document.createElement('canvas');
    c.width = w; c.height = h;
    var g = c.getContext('2d');
    g.fillStyle = '#FFFFFF';
    g.beginPath(); g.arc(w / 2, 6 * r, 6.5 * r, 0, Math.PI * 2); g.fill();
    g.fillRect(w / 2 - 2.5 * r, 10 * r, 5 * r, 6 * r);
    g.fillStyle = '#7A5230'; g.fillRect(w / 2 - 1.2 * r, 10 * r, 2.4 * r, 5.5 * r);
    g.fillStyle = '#3F8A3C'; g.beginPath(); g.arc(w / 2, 6 * r, 5.2 * r, 0, Math.PI * 2); g.fill();
    map.addImage('ws-tree', g.getImageData(0, 0, w, h), { pixelRatio: r });
  }

  /** True when the buildings carry heights: they then stand in 3D and the map tilts. */
  function buildingsIn3d() {
    var b = state.buildings;
    return !!(b && b.geojson && b.geojson.features && b.geojson.features.some(function (f) {
      return f.properties && typeof f.properties.h === 'number';
    }));
  }

  // Where the map is flying to, until it is there. A new movement stops the one under way, and so
  // does a new size: without this the buildings coming in (the map tilts for them) or a page laid
  // out again left the map far from the place, not zoomed in on it (KAN-347).
  var goal = null;

  function pitchWanted() { return buildingsIn3d() ? 50 : 0; }

  function flyToGoal() {
    map.flyTo({ center: goal.center, zoom: goal.zoom, offset: goal.offset, pitch: pitchWanted(), speed: 1.4, essential: true });
  }

  function atGoal() {
    return Math.abs(map.getZoom() - goal.zoom) < 0.01 && Math.abs(map.getPitch() - pitchWanted()) < 0.5;
  }

  function tiltFor3d() {
    if (goal) return flyToGoal();
    var want = pitchWanted();
    if (Math.abs(map.getPitch() - want) > 1) map.easeTo({ pitch: want, duration: 600 });
  }

  function applyBuildings() {
    var b = state.buildings;
    var empty = { type: 'FeatureCollection', features: [] };
    var data = b ? b.geojson : empty;
    addHeightArrow();
    addTreeIcon();
    var source = map.getSource('ws-buildings');
    if (source) {
      source.setData(data);
    } else {
      map.addSource('ws-buildings', { type: 'geojson', data: data });
      map.addLayer({
        id: 'ws-buildings-fill', type: 'fill', source: 'ws-buildings',
        filter: ['all', ['==', ['geometry-type'], 'Polygon'], ['!', ['has', 'h']]],
        paint: { 'fill-color': buildingGrey(), 'fill-opacity': ['case', ['==', ['get', 'main'], 1], 0.38, 0.10] }
      });
      // With heights the buildings stand up, as tall as they are (the shade question).
      map.addLayer({
        id: 'ws-buildings-3d', type: 'fill-extrusion', source: 'ws-buildings',
        filter: ['all', ['==', ['geometry-type'], 'Polygon'], ['has', 'h']],
        paint: { 'fill-extrusion-color': '#C9CFD8', 'fill-extrusion-height': ['get', 'h'],
          // Trees: each slice of the crown starts at its own height.
          'fill-extrusion-base': ['coalesce', ['get', 'b'], 0], 'fill-extrusion-opacity': 0.85, 'fill-extrusion-vertical-gradient': true }
      });
      map.addLayer({
        id: 'ws-buildings-place', type: 'circle', source: 'ws-buildings',
        filter: ['==', ['geometry-type'], 'Point'],
        paint: { 'circle-radius': 7, 'circle-color': '#FFFFFF', 'circle-stroke-width': 4, 'circle-stroke-color': '#2F6FED' }
      });
      map.addLayer({
        id: 'ws-buildings-line', type: 'line', source: 'ws-buildings',
        filter: ['all', ['==', ['geometry-type'], 'Polygon'], ['!', ['has', 'tree']]],
        paint: { 'line-color': buildingGrey(),
          'line-width': ['case', ['==', ['get', 'sel'], 1], 3.5, ['==', ['get', 'main'], 1], 3, 1.2],
          'line-opacity': ['case', ['any', ['==', ['get', 'main'], 1], ['==', ['get', 'sel'], 1]], 1, 0.55] }
      });
      // Each building's height, written on it (the assessment's question about shade).
      map.addLayer({
        id: 'ws-buildings-label', type: 'symbol', source: 'ws-buildings',
        filter: ['all', ['==', ['geometry-type'], 'Polygon'], ['has', 'label'], ['!', ['has', 'tree']]],
        layout: { 'text-field': ['format',
            ['coalesce', ['get', 'num'], ''], {},
            ['image', 'ws-height'], {},
            ' ', {},
            ['get', 'label'], {}],
          'text-font': ['Noto Sans Bold'], 'text-size': 12,
          'text-allow-overlap': false },
        paint: { 'text-color': '#1E2A3A', 'text-halo-color': '#FFFFFF', 'text-halo-width': 1.6 }
      });
      // Each tree: a little tree, its number among the trees, and its height.
      map.addLayer({
        id: 'ws-trees-label', type: 'symbol', source: 'ws-buildings',
        filter: ['all', ['has', 'label'], ['has', 'trunk']],
        layout: { 'text-field': ['format',
            ['image', 'ws-tree'], {},
            ['coalesce', ['get', 'num'], ''], {},
            ['image', 'ws-height'], {},
            ' ', {},
            ['get', 'label'], {}],
          'text-font': ['Noto Sans Bold'], 'text-size': 11, 'text-allow-overlap': false },
        paint: { 'text-color': '#1E2A3A', 'text-halo-color': '#FFFFFF', 'text-halo-width': 1.6 }
      });
    }
    // Keep them above an overlay added later.
    if (map.getLayer('ws-buildings-fill')) map.moveLayer('ws-buildings-fill');
    if (map.getLayer('ws-buildings-3d')) map.moveLayer('ws-buildings-3d');
    if (map.getLayer('ws-buildings-line')) map.moveLayer('ws-buildings-line');
    if (map.getLayer('ws-buildings-place')) map.moveLayer('ws-buildings-place');
    if (map.getLayer('ws-buildings-label')) map.moveLayer('ws-buildings-label');
    if (map.getLayer('ws-trees-label')) map.moveLayer('ws-trees-label');
    // The plot's outline under the buildings, its handles above them.
    if (map.getLayer('ws-plot-fill')) {
      map.moveLayer('ws-plot-fill', 'ws-buildings-fill');
      map.moveLayer('ws-plot-line', 'ws-buildings-fill');
      map.moveLayer('ws-plot-mid');
      map.moveLayer('ws-plot-corner');
    }
    applyBuildingColors();
    tiltFor3d();
  }

  // Place names in the app's language where OpenStreetMap has them.
  function applyLanguage() {
    var layers = map.getStyle().layers;
    if (!labelFields) {
      labelFields = {};
      layers.forEach(function (l) {
        if (l.type !== 'symbol') return;
        try {
          var f = map.getLayoutProperty(l.id, 'text-field');
          // Only place names: road shields show a road number ("ref"), not a name,
          // and turning them into names left them empty.
          if (f !== undefined && /name/.test(JSON.stringify(f))) labelFields[l.id] = f;
        } catch (e) { /* no label */ }
      });
    }
    Object.keys(labelFields).forEach(function (id) {
      var field = ['coalesce', ['get', 'name:' + state.language], ['get', 'name:latin'], ['get', 'name']];
      try { map.setLayoutProperty(id, 'text-field', field); } catch (e) { /* layer gone */ }
    });
  }

  // ---------------------------------------------------------------- overlay

  function overlayOpacity() {
    if (state.overlayHidden) return 0;
    var o = state.overlay;
    return o ? (state.dark && o.kind !== 'rivers' ? o.opacity * .88 : o.opacity) : 0;
  }

  /** The paint property that fades our layer: raster for pictures and tiles, line for rivers. */
  function opacityProperty() {
    return state.overlayKind === 'rivers' ? 'line-opacity' : 'raster-opacity';
  }

  /**
   * Rivers: the reaches follow a ~500 m grid, so from zoom 11 on they fade and the base
   * map's real river bed takes over; they stay clickable and keep their colour.
   * Pictures and tiles: the data is kilometres coarse, so close in it fades and the streets
   * and buildings show (the values stay on the card); full strength up to zoom 11, a quarter
   * from zoom 14.
   */
  function opacityValue(value) {
    if (!value) return value;
    if (state.overlayKind === 'rivers') return ['interpolate', ['linear'], ['zoom'], 10, value, 13, value * 0.4];
    return ['interpolate', ['linear'], ['zoom'], 11, value, 14, value * 0.25];
  }

  function applyOverlayOpacity() {
    if (map.getLayer('ws-overlay')) map.setPaintProperty('ws-overlay', opacityProperty(), opacityValue(overlayOpacity()));
  }

  function setOverlayOpacity(value) {
    if (map.getLayer('ws-overlay')) map.setPaintProperty('ws-overlay', opacityProperty(), opacityValue(value));
  }

  /** The first layer above the land fills (roads, borders, names), not counting our own. */
  function aboveFillsId() {
    var id;
    map.getStyle().layers.some(function (l) {
      if (l.id === 'ws-overlay' || l.type === 'background') return false;
      // Buildings stay above our layer, like the roads, so the place can be recognised.
      if (l.type !== 'fill' || /building/.test(l.id)) { id = l.id; return true; }
      return false;
    });
    return id;
  }

  /** The first layer above the land, the water and the base map's own river lines. */
  function aboveWaterId() {
    var id;
    map.getStyle().layers.some(function (l) {
      if (l.id === 'ws-overlay' || l.type === 'background' || l.type === 'fill') return false;
      if (l.type === 'line' && isWaterLayer(l.id)) return false;
      id = l.id;
      return true;
    });
    return id;
  }

  /**
   * Solar: seas and lakes cover the data, as in the solar atlases.
   * Wind: the data covers them too, because the atlas has values along the coast.
   * Rivers: lakes and seas stay under the lines, which sit above the water.
   */
  function arrangeWater(waterOnTop) {
    var target = waterOnTop ? aboveFillsId() : 'ws-overlay';
    map.getStyle().layers.forEach(function (l) {
      if (l.type === 'fill' && /water/.test(l.id)) {
        try { map.moveLayer(l.id, target); } catch (e) { /* keep order */ }
      }
    });
  }

  /** A value on the layer's scale (log or linear) mapped onto its colours. */
  function riverColor(r) {
    var value = ['to-number', ['get', r.property], 0];
    var lo = r.min, hi = r.max, n = r.colors.length;
    var input = r.log ? ['ln', ['max', value, lo / 10]] : value;
    var a = r.log ? Math.log(lo) : lo, b = r.log ? Math.log(hi) : hi;
    var expr = ['interpolate', ['linear'], input];
    r.colors.forEach(function (c, i) { expr.push(a + (b - a) * i / (n - 1), c); });
    return expr;
  }

  /** Wider lines for bigger rivers, and all of them wider as the map zooms in. */
  function riverWidth(r) {
    function byFlow(thin, wide) {
      return ['interpolate', ['linear'], ['ln', ['max', ['to-number', ['get', r.widthProperty], 0.1], 0.1]],
        Math.log(0.1), thin, Math.log(5000), wide];
    }
    return ['interpolate', ['linear'], ['zoom'],
      0, byFlow(0.9, 2.6), 5, byFlow(1.3, 4.2), 8, byFlow(1.7, 6), 11, byFlow(2, 7), 15, byFlow(2.4, 8)];
  }

  function addOverlay(o, opacity) {
    var b = o.bounds; // west, south, east, north
    state.overlayKind = o.kind;
    if (o.kind === 'rivers') {
      map.addSource('ws-overlay', { type: 'vector', tiles: [o.url], bounds: b, minzoom: 0, maxzoom: o.maxZoom || 10 });
      arrangeWater(true);
      map.addLayer({
        id: 'ws-overlay', type: 'line', source: 'ws-overlay', 'source-layer': o.river.sourceLayer,
        layout: { 'line-cap': 'round', 'line-join': 'round' },
        paint: {
          'line-color': riverColor(o.river), 'line-width': riverWidth(o.river), 'line-opacity': opacityValue(opacity),
          'line-opacity-transition': { duration: 300 }, 'line-color-transition': { duration: 300 }
        }
      }, aboveWaterId());
      addLakeCover();
      state.overlayKey = o.kind + '|' + o.url;
      state.overlayKind = o.kind;
      return;
    }
    var spec = o.kind === 'tiles'
      ? { type: 'raster', tiles: [o.url], tileSize: 256, bounds: b, minzoom: 0, maxzoom: o.maxZoom || 10 }
      : { type: 'image', url: o.url, coordinates: [[b[0], b[3]], [b[2], b[3]], [b[2], b[1]], [b[0], b[1]]] };
    map.addSource('ws-overlay', spec);
    // The data goes over the land (parks, woods, built-up areas included, so it
    // has no holes) and under the roads, borders and names.
    map.addLayer({
      id: 'ws-overlay', type: 'raster', source: 'ws-overlay',
      paint: {
        'raster-opacity': opacityValue(opacity), 'raster-fade-duration': o.kind === 'tiles' ? 200 : 0,
        'raster-resampling': 'linear', 'raster-opacity-transition': { duration: 300 }
      }
    }, aboveFillsId());
    arrangeWater(o.kind !== 'tiles');
    state.overlayKey = o.kind + '|' + o.url;
    state.overlayKind = o.kind;
  }

  function lakeColor() {
    return state.dark ? DARK.water : LIGHT.water;
  }

  /**
   * Lakes and the sea drawn again over the river lines: the river data crosses lakes with
   * straight connecting lines that are not rivers. Rivers drawn as water (wide ones) stay under.
   */
  function addLakeCover() {
    var sources = map.getStyle().sources;
    var base = Object.keys(sources).filter(function (k) { return k !== 'ws-overlay' && sources[k].type === 'vector'; })[0];
    if (!base) return;
    var layers = map.getStyle().layers, above;
    for (var i = 0; i < layers.length - 1; i++) {
      if (layers[i].id === 'ws-overlay') { above = layers[i + 1].id; break; }
    }
    try {
      map.addLayer({
        id: 'ws-lakes', type: 'fill', source: base, 'source-layer': 'water',
        filter: ['match', ['get', 'class'], ['lake', 'ocean'], true, false],
        paint: { 'fill-color': lakeColor(), 'fill-antialias': true }
      }, above);
    } catch (e) { /* the base tiles have no water layer */ }
  }

  function removeOverlay() {
    if (map.getLayer('ws-lakes')) map.removeLayer('ws-lakes');
    if (map.getLayer('ws-overlay')) map.removeLayer('ws-overlay');
    if (map.getSource('ws-overlay')) map.removeSource('ws-overlay');
  }

  function applyOverlay(fade) {
    var o = state.overlay;
    if (!o) return;
    var key = o.kind + '|' + o.url;
    var source = map.getSource('ws-overlay');
    if (!source) { addOverlay(o, overlayOpacity()); return; }
    if (key === state.overlayKey) {
      // Same river tiles, another layer: only the colours change.
      if (o.kind === 'rivers') map.setPaintProperty('ws-overlay', 'line-color', riverColor(o.river));
      applyOverlayOpacity();
      return;
    }
    var token = ++state.overlayToken;
    if (o.kind === 'image' && state.overlayKind === 'image') {
      var b = o.bounds;
      var coords = [[b[0], b[3]], [b[2], b[3]], [b[2], b[1]], [b[0], b[1]]];
      state.overlayKey = key;
      if (!fade) { source.updateImage({ url: o.url, coordinates: coords }); return; }
      setOverlayOpacity(0);
      setTimeout(function () {
        if (token !== state.overlayToken || !map) return;
        source.updateImage({ url: o.url, coordinates: coords });
        setTimeout(applyOverlayOpacity, 80);
      }, 280);
      return;
    }
    // Between a picture, tiles and rivers, or between tile sets: fade out, swap, fade in.
    setOverlayOpacity(0);
    setTimeout(function () {
      if (token !== state.overlayToken || !map) return;
      removeOverlay();
      addOverlay(state.overlay, 0);
      setTimeout(applyOverlayOpacity, 80);
    }, fade ? 280 : 0);
  }

  // ---------------------------------------------------------------- breeze

  var BREEZE_CSS =
    '.ws-breeze{position:absolute;inset:0;z-index:5;pointer-events:none;overflow:hidden;animation:wsBzOut 3.5s ease forwards}' +
    '.ws-breeze .g{position:absolute;left:0;width:62%;border-radius:50%;background:radial-gradient(closest-side,var(--bzc),transparent);' +
    'filter:blur(14px);opacity:0;transform:translateX(-80%);animation:wsGust var(--d,2.4s) cubic-bezier(.4,.05,.3,1) var(--dl,0ms) forwards}' +
    '.ws-breeze .lf{position:absolute;left:0;opacity:0;animation:wsLeaf var(--d,2.6s) cubic-bezier(.45,.05,.35,1) var(--dl,0ms) forwards}' +
    '.ws-breeze .lf svg{width:100%;height:100%;animation:wsSpin var(--sp,.9s) linear infinite;filter:drop-shadow(0 1px 1px rgba(0,0,0,.25))}' +
    '.ws-breeze .tb{position:absolute;left:24%;top:52%;width:86px;height:118px;transform:translate(-50%,-100%);' +
    'animation:wsTb 3s cubic-bezier(.2,.9,.3,1) forwards;filter:drop-shadow(0 6px 10px var(--tws))}' +
    '.ws-breeze .tb svg{width:100%;height:100%;overflow:visible}' +
    '.ws-breeze .tb .rotor{transform-origin:43px 36px;animation:wsRot 3s cubic-bezier(.3,.1,.4,1) forwards}' +
    '.ws-breeze.phone .tb{width:64px;height:88px;left:26%;top:44%}' +
    '@keyframes wsGust{0%{opacity:0;transform:translateX(-80%) scaleY(.7)}25%{opacity:1}70%{opacity:.85}100%{opacity:0;transform:translateX(175%) scaleY(1.15)}}' +
    '@keyframes wsLeaf{0%{opacity:0;transform:translate(-5vw,0)}12%{opacity:1}35%{transform:translate(calc(var(--w)*.32),calc(var(--a)*-1))}' +
    '60%{transform:translate(calc(var(--w)*.6),var(--a))}85%{opacity:1}100%{opacity:0;transform:translate(calc(var(--w)*1.02),calc(var(--a)*-.6))}}' +
    '@keyframes wsSpin{0%{transform:rotate(0) scaleX(1)}50%{transform:rotate(200deg) scaleX(.35)}100%{transform:rotate(360deg) scaleX(1)}}' +
    '@keyframes wsTb{0%{opacity:0;transform:translate(-50%,-92%) scale(.9)}18%{opacity:1;transform:translate(-50%,-100%) scale(1)}72%{opacity:1}100%{opacity:0;transform:translate(-50%,-100%) scale(1)}}' +
    '@keyframes wsRot{from{transform:rotate(0)}to{transform:rotate(760deg)}}' +
    '@keyframes wsBzOut{0%,70%{opacity:1}100%{opacity:0}}';

  function playBreeze() {
    if (!container) return;
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    if (!document.getElementById('ws-breeze-style')) {
      var st = document.createElement('style');
      st.id = 'ws-breeze-style';
      st.textContent = BREEZE_CSS;
      document.head.appendChild(st);
    }
    var old = container.querySelector('.ws-breeze');
    if (old) old.remove();
    var W = container.clientWidth, H = container.clientHeight;
    var dark = state.dark;
    var gustColor = dark ? 'rgba(170,200,245,.32)' : 'rgba(150,188,232,.5)';
    var tower = dark ? '#DCE6F4' : '#ffffff';
    var shadow = dark ? 'rgba(0,0,0,.5)' : 'rgba(30,58,110,.55)';
    var leafA = dark ? '#8CC07A' : '#7FB069', leafB = dark ? '#D6B25E' : '#C9A24B';
    var el = document.createElement('div');
    el.className = 'ws-breeze' + (W < 600 ? ' phone' : '');
    el.setAttribute('aria-hidden', 'true');
    el.style.setProperty('--bzc', gustColor);
    el.style.setProperty('--tws', shadow);
    var html = '';
    // Soft gusts: blurred, airy bands that sweep across.
    [[.18, 46, 0, 2.3], [.36, 70, 260, 2.5], [.55, 54, 120, 2.2], [.72, 80, 420, 2.6], [.86, 40, 600, 2.3]].forEach(function (g) {
      html += '<i class="g" style="top:' + (g[0] * H - g[1] / 2) + 'px;height:' + g[1] + 'px;--dl:' + g[2] + 'ms;--d:' + g[3] + 's"></i>';
    });
    // A few leaves carried by the breeze.
    function leaf(color) {
      return '<svg viewBox="0 0 20 20"><path fill="' + color + '" d="M2 18 C 2 8, 9 2, 18 2 C 18 11, 12 18, 2 18 Z"/>' +
        '<path d="M3 17 L 15 5" stroke="rgba(0,0,0,.18)" stroke-width="1" fill="none"/></svg>';
    }
    [[.22, 180, leafA, 2.6, .8, 18], [.41, 520, leafB, 2.4, 1.1, 26], [.6, 320, leafA, 2.8, .7, 14], [.33, 760, leafA, 2.3, .95, 22],
      [.7, 640, leafB, 2.5, 1.2, 16]].forEach(function (l, i) {
      var size = i % 2 ? 11 : 14;
      html += '<span class="lf" style="top:' + (l[0] * H) + 'px;width:' + size + 'px;height:' + size + 'px;--dl:' + l[1] +
        'ms;--d:' + l[3] + 's;--sp:' + l[4] + 's;--a:' + l[5] + 'px;--w:' + W + 'px">' + leaf(l[2]) + '</span>';
    });
    // A turbine that spins up and fades.
    var blade = 'M43 36 C 41 26, 41.6 12, 43.6 2 C 45.4 12, 45.4 26, 43.8 36 Z';
    html += '<div class="tb"><svg viewBox="0 0 86 118"><path fill="' + tower + '" d="M41.2 38 L44.8 38 L46.6 118 L39.4 118 Z"/>' +
      '<g class="rotor"><path fill="' + tower + '" d="' + blade + '"/><path fill="' + tower + '" d="' + blade + '" transform="rotate(120 43 36)"/>' +
      '<path fill="' + tower + '" d="' + blade + '" transform="rotate(240 43 36)"/>' +
      '<circle cx="43" cy="36" r="3.4" fill="' + tower + '" stroke="' + shadow + '" stroke-width=".6"/></g></svg></div>';
    el.innerHTML = html;
    container.insertBefore(el, shield);
    setTimeout(function () { el.remove(); }, 3600);
  }

  // Roads around a place, from the base map's tiles (OpenMapTiles "transportation"), with how
  // far from their middle line nothing may be: [{w: half width in m, c: [[lat, lon], ...]}].
  var ROAD_HALF_WIDTH = { motorway: 12, trunk: 10, primary: 8, secondary: 6, tertiary: 5, minor: 4, service: 3,
    track: 2, raceway: 6, busway: 4, rail: 3, transit: 3 };

  function roadsNear(lon, lat, metres) {
    var sources = map.getStyle().sources;
    var vector = Object.keys(sources).filter(function (k) { return sources[k].type === 'vector'; })[0];
    if (!vector) return [];
    var dLat = metres / 111195, dLon = dLat / Math.max(0.05, Math.cos(lat * Math.PI / 180));
    var w = lon - dLon, e = lon + dLon, s = lat - dLat, n = lat + dLat;
    var out = [], seen = {};
    map.querySourceFeatures(vector, { sourceLayer: 'transportation' }).forEach(function (f) {
      var half = ROAD_HALF_WIDTH[f.properties['class']];
      if (!half || f.properties.brunnel === 'tunnel') return;
      var g = f.geometry, lines = g.type === 'LineString' ? [g.coordinates] : g.type === 'MultiLineString' ? g.coordinates : [];
      lines.forEach(function (line) {
        // Near when a segment's box overlaps ours: a long straight road can cross with no point inside.
        var near = line.some(function (c, i) {
          var d = i + 1 < line.length ? line[i + 1] : c;
          return Math.max(c[0], d[0]) >= w && Math.min(c[0], d[0]) <= e && Math.max(c[1], d[1]) >= s && Math.min(c[1], d[1]) <= n;
        });
        if (!near) return;
        var key = JSON.stringify(line);
        if (seen[key]) return; // the same road from two tiles
        seen[key] = true;
        out.push({ w: half, c: line.map(function (c) { return [c[1], c[0]]; }) });
      });
    });
    return out;
  }

  function addCountryBorders() {
    var sources = map.getStyle().sources;
    var vector = Object.keys(sources).filter(function (k) { return sources[k].type === 'vector'; })[0];
    if (!vector) return;
    try {
      map.addLayer({
        id: 'ws-border', type: 'line', source: vector, 'source-layer': 'boundary',
        filter: ['all', ['==', ['get', 'admin_level'], 2], ['!=', ['get', 'maritime'], 1]],
        paint: { 'line-color': '#1E3A6E', 'line-opacity': .5, 'line-width': ['interpolate', ['linear'], ['zoom'], 3, .6, 8, 1.6] }
      });
    } catch (e) { /* the tiles have no such layer */ }
  }

  // ---------------------------------------------------------------- API

  window.WeShapeMap = {
    version: VERSION,

    /**
     * el: the element to draw in. opts: {dark, language, bounds:[w,s,e,n],
     * padding:[top,right,bottom,left], attribution}. onClick(lon, lat, zoom), onError(message).
     */
    mount: function (el, opts, onClick, onError) {
      state.onClick = onClick;
      state.onError = onError;
      state.dark = !!opts.dark;
      state.language = opts.language || 'en';
      container = el;
      // Told before the element existed (a reload straight onto another tab, Gál Timea 2026-12-15): a map that
      // takes no clicks takes no mouse either, or its crosshair would show over the page above it.
      container.style.pointerEvents = state.interactive ? 'auto' : 'none';
      log('mount', opts);
      // The map and, above it, invisible blockers where Flutter draws its
      // controls. A blocker is a sibling of the map, not inside it, so a click
      // on the search or the card bubbles up to Flutter but never reaches the map.
      el.style.position = 'relative';
      el.innerHTML = '';
      mapDiv = document.createElement('div');
      mapDiv.style.cssText = 'position:absolute;inset:0';
      shield = document.createElement('div');
      shield.style.cssText = 'position:absolute;inset:0;pointer-events:none;z-index:10';
      if (!state.interactive) shield.style.display = 'none';
      el.appendChild(mapDiv);
      el.appendChild(shield);
      Promise.all([loadLibrary(), whenSized(el)]).then(function () {
        if (container !== el) return; // unmounted meanwhile
        log('maplibre ready, container', el.clientWidth + 'x' + el.clientHeight);
        var p = opts.padding || [0, 0, 0, 0];
        map = new maplibregl.Map({
          container: mapDiv,
          style: STYLE_URL,
          bounds: opts.bounds,
          fitBoundsOptions: { padding: { top: p[0], right: p[1], bottom: p[2], left: p[3] } },
          attributionControl: false,
          dragRotate: false,
          pitchWithRotate: false,
          minZoom: 3,
          // Deep enough to tell one house from the next when picking the building.
          maxZoom: 19
        });
        map.touchZoomRotate.disableRotation();
        state.attribution = opts.attribution || '';
        addAttributionStyle();
        applyAttributionLook();
        attributionControl = newAttribution();
        map.addControl(attributionControl, 'bottom-left');
        placeAttribution();
        map.on('error', function (e) {
          console.warn('[WeShapeMap] error', e && e.error);
          if (!loaded && state.onError) state.onError(String((e && e.error && e.error.message) || 'map error'));
        });
        window.__weShapeMapInstance = map; // for debugging in the browser console
        map.on('load', function () {
          loaded = true;
          log('style loaded', map.getStyle().layers.length + ' layers');
          addCountryBorders();
          applyOverlay(false);
          applyColors();
          applyLanguage();
          var queued = pending; pending = [];
          queued.forEach(function (fn) { fn(); });
        });
        // Drawing a rectangle by dragging (see setDrawMode).
        // A plot corner pressed: it is dragged; otherwise maybe a rectangle is drawn.
        map.on('mousedown', function (e) { if (!plotStart(e)) drawStart(e); });
        map.on('touchstart', function (e) { if (!plotStart(e)) drawStart(e); });
        map.on('mousemove', function (e) {
          if (plotDrag || drag || state.drawMode) return;
          map.getCanvas().style.cursor = plotHandleAt(e.point, 6) ? 'move' : 'crosshair';
        });
        map.on('click', function (e) {
          if (!state.interactive || !state.onClick) return;
          // Phones send a late "click" after a tap; if the tap closed a card, its blocker is gone
          // by then and the click would land on the map as a new pick (see setBlockers).
          if (Date.now() - (state.blockerPressAt || 0) < 800) return;
          // The click that ends a drawn rectangle is not a click.
          if (state.drawMode || Date.now() - (state.drawnAt || 0) < 500) return;
          // Two clicks (or taps) close together in time and place make a double click; the
          // assessment marks with it while the map can still be moved (see setPeek).
          var now = Date.now(), last = state.lastClick, isDouble = false;
          if (last && now - last.t < 400 && Math.abs(e.point.x - last.x) < 24 && Math.abs(e.point.y - last.y) < 24) {
            isDouble = true;
            state.lastClick = null;
          } else {
            state.lastClick = { t: now, x: e.point.x, y: e.point.y };
          }
          // In 3D the ground under the pointer is not the building seen there: name that one.
          var building = null;
          try {
            if (buildingsIn3d() && map.getLayer('ws-buildings-3d')) {
              var hit = map.queryRenderedFeatures(e.point, { layers: ['ws-buildings-3d'] });
              if (hit.length && hit[0].properties && hit[0].properties.id) building = String(hit[0].properties.id);
            }
          } catch (err) { log('3d pick failed', err); }
          if (building) state.onClick(e.lngLat.lng, e.lngLat.lat, map.getZoom(), isDouble, building);
          else state.onClick(e.lngLat.lng, e.lngLat.lat, map.getZoom(), isDouble);
        });
        map.on('moveend', function () { if (goal && atGoal()) goal = null; });
        // The person moves or zooms the map: it is theirs from then on.
        ['mousedown', 'touchstart', 'wheel'].forEach(function (name) { map.on(name, function () { goal = null; }); });
        map.getCanvas().style.cursor = 'crosshair';
        map.on('dragstart', function () { map.getCanvas().style.cursor = 'grabbing'; });
        map.on('dragend', function () { map.getCanvas().style.cursor = 'crosshair'; });
        resizeObserver = new ResizeObserver(function () {
          if (!map) return;
          map.resize();
          if (goal) flyToGoal();
        });
        resizeObserver.observe(el);
      }).catch(function (e) {
        console.warn('[WeShapeMap] mount failed', e);
        if (state.onError) state.onError(String(e && e.message || e));
      });
    },

    setDark: function (dark) {
      state.dark = !!dark;
      applyAttributionLook();
      whenLoaded(applyColors);
    },

    setLanguage: function (code) {
      state.language = code;
      whenLoaded(applyLanguage);
    },

    /** bounds: [west, south, east, north]; the picture's rows are in Web Mercator. */
    setOverlay: function (url, bounds, opacity) {
      var had = !!state.overlay;
      state.overlay = { kind: 'image', url: url, bounds: bounds, opacity: opacity };
      whenLoaded(function () { applyOverlay(had); });
    },

    /** Map tiles instead of a single picture; url has {z}/{x}/{y}; tiles exist up to maxZoom. */
    setTileOverlay: function (url, bounds, opacity, maxZoom) {
      var had = !!state.overlay;
      state.overlay = { kind: 'tiles', url: url, bounds: bounds, opacity: opacity, maxZoom: maxZoom };
      whenLoaded(function () { applyOverlay(had); });
    },

    /**
     * River lines from vector tiles instead of a picture: url has {z}/{x}/{y}; style is a
     * JSON string {sourceLayer, property, min, max, log, colors, widthProperty}: the line
     * colour follows that value on the scale, the width follows widthProperty (mean flow).
     */
    setRiverOverlay: function (url, bounds, opacity, maxZoom, style) {
      var had = !!state.overlay;
      state.overlay = { kind: 'rivers', url: url, bounds: bounds, opacity: opacity, maxZoom: maxZoom, river: JSON.parse(style) };
      whenLoaded(function () { applyOverlay(had); });
    },

    /** Replaces the data credit in the attribution line. */
    setAttribution: function (html) {
      if (html === state.attribution) return;
      state.attribution = html;
      whenLoaded(function () {
        if (attributionControl) map.removeControl(attributionControl);
        attributionControl = newAttribution();
        map.addControl(attributionControl, 'bottom-left');
        var corner = container && container.querySelector('.maplibregl-ctrl-bottom-left');
        placeAttribution();
      });
    },

    playBreeze: function () { playBreeze(); },

    fitBounds: function (bounds, top, right, bottom, left, animate) {
      whenLoaded(function () {
        goal = null;
        map.fitBounds([[bounds[0], bounds[1]], [bounds[2], bounds[3]]],
          { padding: { top: top, right: right, bottom: bottom, left: left }, animate: !!animate, duration: 900 });
      });
    },

    flyTo: function (lon, lat, zoom, offsetX, offsetY) {
      whenLoaded(function () {
        goal = { center: [lon, lat], zoom: zoom, offset: [offsetX, offsetY] };
        flyToGoal();
      });
    },

    /**
     * Something drawn by the person (the outline of a new thing): a FeatureCollection string
     * of its area, its line and its corners, drawn in color. Empty string clears it.
     */
    setDrawing: function (geojson, color) {
      state.drawing = geojson ? { geojson: JSON.parse(geojson), color: color } : null;
      whenLoaded(applyDrawing);
    },

    /** On: pressing and dragging on the map draws a rectangle instead of moving the map. */
    /** [line]: a straight line from where the press starts to where it ends (a row of trees). */
    setDrawMode: function (on, line, solid, keep) {
      state.drawMode = !!on;
      state.drawLine = !!line;
      state.drawSolid = +solid || 0;
      state.drawKeep = !!keep;
      if (drag) drawEnd();
      drag = null;
      whenLoaded(function () {
        if (on) map.dragPan.disable(); else map.dragPan.enable();
        map.getCanvas().style.cursor = 'crosshair';
      });
    },

    /** fn(json): a rectangle was drawn; json is its corners [[lat, lon], ...]. */
    setOnDraw: function (fn) { state.onDraw = fn; },

    /**
     * The person's plot: corners [[lat, lon], ...] (none: no plot), drawn in color; while
     * editable its corners can be dragged and new ones pulled out of its sides.
     */
    setPlot: function (json, color, editable) {
      var corners = json ? JSON.parse(json) : [];
      if (plotDrag) return;
      state.plot = corners.length >= 3
        ? { ring: corners.map(function (c) { return [c[1], c[0]]; }), color: color, editable: !!editable }
        : null;
      whenLoaded(applyPlot);
    },

    /** fn(json): a corner of the plot was moved; json is all its corners [[lat, lon], ...]. */
    setOnPlot: function (fn) { state.onPlot = fn; },

    /** fn(json): the roads asked for with requestRoads, as [{w, c: [[lat, lon], ...]}]. */
    setOnRoads: function (fn) { state.onRoads = fn; },

    /** The roads within metres of a place, once the map has drawn its tiles there. */
    requestRoads: function (lon, lat, metres) {
      whenLoaded(function () {
        var send = function () { if (state.onRoads) state.onRoads(JSON.stringify(roadsNear(lon, lat, metres))); };
        if (map.loaded() && !map.isMoving()) send();
        map.once('idle', send);
      });
    },

    /** On: a double click marks a point instead of zooming in (the assessment's map). */
    setPeek: function (on) {
      state.peek = !!on;
      whenLoaded(function () {
        if (!on) goal = null;
        if (on) map.doubleClickZoom.disable(); else map.doubleClickZoom.enable();
      });
    },

    /** Like flyTo, without the flight: the map is there at once. */
    jumpTo: function (lon, lat, zoom, offsetX, offsetY) {
      whenLoaded(function () {
        goal = null;
        // The tilt too, or the one under way would stop here.
        map.easeTo({ center: [lon, lat], zoom: zoom, offset: [offsetX, offsetY], pitch: pitchWanted(), duration: 0 });
      });
    },

    /**
     * A thin red post at a corner of a building, from the ground to its top (h metres), while its
     * height is typed: the whole height is asked, not one level's (Gál Timea, 2026-12-05).
     * h <= 0 takes it away.
     */
    setHeightGuide: function (lon, lat, h) {
      whenLoaded(function () {
        var half = 0.2, dLat = half / 111195, dLon = half / (111195 * Math.cos(lat * Math.PI / 180));
        var data = { type: 'FeatureCollection', features: h > 0 ? [{
          type: 'Feature', properties: { h: h },
          geometry: { type: 'Polygon', coordinates: [[[lon - dLon, lat - dLat], [lon + dLon, lat - dLat],
            [lon + dLon, lat + dLat], [lon - dLon, lat + dLat], [lon - dLon, lat - dLat]]] }
        }] : [] };
        var source = map.getSource('ws-height-guide');
        if (source) {
          source.setData(data);
        } else {
          map.addSource('ws-height-guide', { type: 'geojson', data: data });
          map.addLayer({ id: 'ws-height-guide', type: 'fill-extrusion', source: 'ws-height-guide',
            paint: { 'fill-extrusion-color': '#E5484D', 'fill-extrusion-height': ['get', 'h'],
              'fill-extrusion-base': 0, 'fill-extrusion-opacity': 1 } });
        }
        map.moveLayer('ws-height-guide');
      });
    },

    setMarker: function (lon, lat, color) {
      whenLoaded(function () {
        if (!marker) {
          var el = document.createElement('div');
          el.style.cssText = 'width:44px;height:44px;display:grid;place-items:center;pointer-events:none';
          el.innerHTML = '<b style="position:absolute;width:44px;height:44px;border-radius:50%;border:2px solid;opacity:0;animation:wsping 2s ease-out infinite"></b>' +
            '<i style="width:14px;height:14px;border-radius:50%;background:#fff;border:3px solid;box-shadow:0 2px 8px rgba(0,0,0,.4)"></i>';
          if (!document.getElementById('ws-ping-style')) {
            var st = document.createElement('style');
            st.id = 'ws-ping-style';
            st.textContent = '@keyframes wsping{0%{transform:scale(.3);opacity:.9}100%{transform:scale(1.2);opacity:0}}';
            document.head.appendChild(st);
          }
          marker = new maplibregl.Marker({ element: el });
        }
        var node = marker.getElement();
        node.firstChild.style.borderColor = color;
        node.lastChild.style.borderColor = color;
        marker.setLngLat([lon, lat]).addTo(map);
      });
    },

    /**
     * Building outlines: geojson is a FeatureCollection string whose features have
     * properties.main = 1 for the picked building; color is its accent. Empty string clears.
     */
    setBuildings: function (geojson, color) {
      state.buildings = geojson ? { geojson: JSON.parse(geojson), color: color } : null;
      whenLoaded(applyBuildings);
    },

    /** Hides the resource layer (and shows it again), e.g. while the map only shows the buildings. */
    setOverlayVisible: function (visible) {
      state.overlayHidden = !visible;
      whenLoaded(applyOverlayOpacity);
    },

    clearMarker: function () {
      whenLoaded(function () { if (marker) marker.remove(); });
    },

    zoomIn: function () { whenLoaded(function () { map.zoomIn(); }); },
    zoomOut: function () { whenLoaded(function () { map.zoomOut(); }); },

    /** Off while a Flutter menu or dialog covers the map, so clicks meant for it don't reach the map. */
    setInteractive: function (on) {
      state.interactive = !!on;
      if (container) container.style.pointerEvents = on ? 'auto' : 'none';
      // Off (another tab over the map): the blockers, which take the mouse themselves, go too, and the map's
      // crosshair is let go, so the page above shows the usual pointer (Gál Timea, 2026-12-15).
      if (shield) shield.style.display = on ? '' : 'none';
      if (!on && map) map.getCanvas().style.cursor = '';
    },

    /** Lifts the attribution line above Flutter's bottom dock when they would overlap. */
    setAttributionBottom: function (px) {
      state.attributionBottom = px;
      placeAttribution();
    },

    /** Keeps the credits narrower than this, so they fit beside Flutter's bottom dock (0: no limit). */
    setAttributionWidth: function (px) {
      state.attributionWidth = px;
      placeAttribution();
    },

    /** Rectangles [x, y, width, height, x, y, ...] in pixels where Flutter draws controls. */
    setBlockers: function (flat) {
      if (!shield) return;
      var n = Math.floor(flat.length / 4);
      while (shield.children.length > n) shield.removeChild(shield.lastChild);
      while (shield.children.length < n) {
        var b = document.createElement('div');
        b.style.cssText = 'position:absolute;pointer-events:auto';
        // A press on a Flutter control: the click that may follow is not a pick on the map.
        b.addEventListener('pointerdown', function () { state.blockerPressAt = Date.now(); });
        b.addEventListener('touchstart', function () { state.blockerPressAt = Date.now(); }, { passive: true });
        shield.appendChild(b);
      }
      for (var i = 0; i < n; i++) {
        var st = shield.children[i].style;
        st.left = flat[i * 4] + 'px';
        st.top = flat[i * 4 + 1] + 'px';
        st.width = flat[i * 4 + 2] + 'px';
        st.height = flat[i * 4 + 3] + 'px';
      }
    },

    destroy: function () {
      if (resizeObserver) resizeObserver.disconnect();
      if (map) map.remove();
      map = null; loaded = false; container = null; mapDiv = null; shield = null; original = null; labelFields = null; marker = null;
      resizeObserver = null; pending = []; goal = null; state.overlay = null; state.buildings = null; state.drawing = null; state.plot = null; state.overlayKey = null; state.overlayKind = null;
      attributionControl = null;
    }
  };
})();
