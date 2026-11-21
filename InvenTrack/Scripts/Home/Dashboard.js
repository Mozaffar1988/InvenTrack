/* Dashboard charts - plain SVG, no chart library required.
   Data comes from window.DASHBOARD_DATA (rendered by DashboardV1.cshtml). */
(function () {
    "use strict";

    var data = window.DASHBOARD_DATA || { trend: [], status: [] };
    var NS = "http://www.w3.org/2000/svg";

    var SERIES = {
        value: [
            { key: "poValue", name: "PO value", color: "#0d7a6f" },
            { key: "grnValue", name: "Received value", color: "#7c8cf8" }
        ],
        count: [
            { key: "req", name: "Requisitions", color: "#94a3b8" },
            { key: "po", name: "Purchase orders", color: "#0d7a6f" },
            { key: "grn", name: "GRNs", color: "#7c8cf8" }
        ]
    };

    var STATUS_COLORS = { approved: "#15803d", pending: "#d97706", rejected: "#dc2626" };

    function el(name, attrs, parent) {
        var node = document.createElementNS(NS, name);
        for (var k in attrs) if (attrs.hasOwnProperty(k)) node.setAttribute(k, attrs[k]);
        if (parent) parent.appendChild(node);
        return node;
    }

    function fmt(v) {
        v = Number(v) || 0;
        if (Math.abs(v) >= 1e6) return (v / 1e6).toFixed(1).replace(/\.0$/, "") + "M";
        if (Math.abs(v) >= 1e4) return (v / 1e3).toFixed(1).replace(/\.0$/, "") + "k";
        return v.toLocaleString(undefined, { maximumFractionDigits: 2 });
    }

    function full(v) {
        return (Number(v) || 0).toLocaleString(undefined, { maximumFractionDigits: 2 });
    }

    function niceMax(max) {
        if (max <= 0) return 4;
        var exp = Math.pow(10, Math.floor(Math.log(max) / Math.LN10));
        var steps = [1, 2, 2.5, 5, 10];
        for (var i = 0; i < steps.length; i++) {
            if (steps[i] * exp >= max) return steps[i] * exp;
        }
        return 10 * exp;
    }

    /* ---------- Grouped bar chart ---------- */
    var trendMode = "value";

    function drawTrend() {
        var host = document.getElementById("trendChart");
        var legend = document.getElementById("trendLegend");
        if (!host) return;

        var series = SERIES[trendMode];
        var rows = data.trend || [];

        legend.innerHTML = series.map(function (s) {
            return '<span><i style="background:' + s.color + '"></i>' + s.name + "</span>";
        }).join("");

        host.innerHTML = "";
        var W = host.clientWidth - 24, H = host.clientHeight - 18;
        if (W < 50 || !rows.length) return;

        var pad = { t: 12, r: 6, b: 26, l: 46 };
        var cw = W - pad.l - pad.r, ch = H - pad.t - pad.b;

        var max = 0;
        rows.forEach(function (r) { series.forEach(function (s) { max = Math.max(max, Number(r[s.key]) || 0); }); });
        max = niceMax(max);

        var svg = el("svg", { viewBox: "0 0 " + W + " " + H, preserveAspectRatio: "none" }, host);

        // grid + y axis
        var grid = el("g", { "class": "grid" }, svg), axis = el("g", { "class": "axis" }, svg);
        for (var i = 0; i <= 4; i++) {
            var y = pad.t + ch - (ch * i / 4);
            if (i > 0) el("line", { x1: pad.l, x2: W - pad.r, y1: y, y2: y }, grid);
            var t = el("text", { x: pad.l - 8, y: y + 4, "text-anchor": "end" }, axis);
            t.textContent = fmt(max * i / 4);
        }
        el("line", { "class": "baseline", x1: pad.l, x2: W - pad.r, y1: pad.t + ch, y2: pad.t + ch }, svg);

        var slot = cw / rows.length;
        var groupW = Math.min(slot * 0.68, 22 * series.length + 8);
        var barW = Math.max(3, (groupW - (series.length - 1) * 2) / series.length);
        var showEvery = W < 480 ? 2 : 1;

        var tip = document.createElement("div");
        tip.className = "db-tip";
        host.appendChild(tip);

        rows.forEach(function (r, idx) {
            var gx = pad.l + slot * idx + (slot - groupW) / 2;

            series.forEach(function (s, si) {
                var v = Number(r[s.key]) || 0;
                var h = max ? ch * v / max : 0;
                if (v > 0 && h < 2) h = 2;
                el("rect", {
                    x: gx + si * (barW + 2), y: pad.t + ch - h,
                    width: barW, height: h, rx: Math.min(3, barW / 2), fill: s.color
                }, svg);
            });

            if (idx % showEvery === 0) {
                var lbl = el("text", { x: pad.l + slot * idx + slot / 2, y: H - 6, "text-anchor": "middle" }, axis);
                lbl.textContent = r.label;
            }

            // hover target for the whole month
            var hit = el("rect", { "class": "col-hit", x: pad.l + slot * idx, y: pad.t, width: slot, height: ch }, svg);
            hit.addEventListener("mouseenter", function () {
                tip.innerHTML = "<b>" + r.label + "</b>" + series.map(function (s) {
                    return '<div><i style="background:' + s.color + '"></i>' + s.name + ": " + full(r[s.key]) + "</div>";
                }).join("");
                tip.style.left = (12 + (pad.l + slot * idx + slot / 2) * host.clientWidth / (W + 24)) + "px";
                tip.style.top = (pad.t + 4) + "px";
                tip.style.display = "block";
            });
            hit.addEventListener("mouseleave", function () { tip.style.display = "none"; });
        });
    }

    /* ---------- Donut ---------- */
    function drawStatus() {
        var host = document.getElementById("statusChart");
        if (!host) return;
        host.innerHTML = "";

        var rows = data.status || [];
        var total = rows.reduce(function (a, r) { return a + (Number(r.count) || 0); }, 0);

        var svg = el("svg", { viewBox: "0 0 120 120" }, host);
        var R = 48, C = 2 * Math.PI * R;
        el("circle", { cx: 60, cy: 60, r: R, fill: "none", stroke: "#eef1f6", "stroke-width": 14 }, svg);

        var offset = 0, gap = rows.length > 1 ? 1.5 : 0;
        rows.forEach(function (r) {
            var len = total ? C * r.count / total : 0;
            if (len <= 0) return;
            var c = el("circle", {
                cx: 60, cy: 60, r: R, fill: "none",
                stroke: STATUS_COLORS[(r.status || "").toLowerCase()] || "#94a3b8",
                "stroke-width": 14,
                "stroke-dasharray": Math.max(0, len - gap) + " " + (C - Math.max(0, len - gap)),
                "stroke-dashoffset": -offset,
                transform: "rotate(-90 60 60)"
            }, svg);
            var title = el("title", {}, c);
            title.textContent = r.status + ": " + r.count + " PO(s), value " + full(r.value);
            offset += len;
        });

        var t = el("text", { x: 60, y: 60, "text-anchor": "middle", "class": "total" }, svg);
        t.textContent = total;
        var cap = el("text", { x: 60, y: 76, "text-anchor": "middle", "class": "cap" }, svg);
        cap.textContent = total === 1 ? "purchase order" : "purchase orders";
    }

    /* ---------- Wire up ---------- */
    var toggle = document.getElementById("trendToggle");
    if (toggle) {
        toggle.addEventListener("click", function (e) {
            var btn = e.target.closest ? e.target.closest("button") : e.target;
            if (!btn || !btn.getAttribute("data-mode")) return;
            trendMode = btn.getAttribute("data-mode");
            var all = toggle.querySelectorAll("button");
            for (var i = 0; i < all.length; i++) all[i].classList.toggle("active", all[i] === btn);
            drawTrend();
        });
    }

    var timer;
    window.addEventListener("resize", function () {
        clearTimeout(timer);
        timer = setTimeout(drawTrend, 120);
    });

    // AdminLTE sidebar toggle changes the content width
    if (window.jQuery) {
        jQuery(document).on("click", ".sidebar-toggle", function () { setTimeout(drawTrend, 350); });
    }

    drawTrend();
    drawStatus();
})();
