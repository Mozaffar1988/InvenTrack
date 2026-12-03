/* Inventory module - generic document form (header + item lines) */
(function ($) {
    'use strict';
    var cfg = window.INV;
    if (!cfg) return;

    var $tb = $('#lines tbody');
    var token = $('input[name="__RequestVerificationToken"]').first().val();
    var lockedByRef = false;   // lines come from a requisition

    // also escapes quotes: values are put inside value="..." attributes
    function esc(s) {
        return String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
            .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
    }
    function num(v) { var n = parseFloat(v); return isNaN(n) ? null : n; }
    function fmt(v) { return v == null || v === '' ? '' : (Math.round(parseFloat(v) * 10000) / 10000).toLocaleString('en-US', { maximumFractionDigits: 4 }); }
    function show(type, text) {
        $('#msg').html('<div class="alert alert-' + type + '">' + esc(text) + '</div>');
        $('html,body').animate({ scrollTop: 0 }, 150);
    }
    function field(name) { return $('#f_' + name); }

    // which info column shows live stock
    var stockTarget = null;
    if (!cfg.readOnly && cfg.stockField) {
        if (cfg.info1Label === 'Available' || cfg.info1Label === 'System Qty') stockTarget = 'info1';
        else if (cfg.info2Label === 'Available') stockTarget = 'info2';
    }

    function itemOptions(selected) {
        var h = '';
        $.each(cfg.items, function (_, i) {
            h += '<option value="' + esc(i.id) + '" data-unit="' + esc(i.unit) + '"' + (String(i.id) === String(selected) ? ' selected' : '') + '>' + esc(i.text) + '</option>';
        });
        return h;
    }

    function renumber() { $tb.find('tr').each(function (i) { $(this).find('td.sl').text(i + 1); }); }

    function addRow(l) {
        l = l || {};
        var ro = cfg.readOnly;
        var tr = $('<tr/>');
        if (l.RefID) tr.attr('data-ref', l.RefID);
        var html = '<td class="sl"></td>';
        var itemLocked = ro || !!l.RefID;
        if (itemLocked) {
            html += '<td><input type="hidden" class="item" value="' + esc(l.ItemID) + '"/>' + esc(l.ItemName) + '</td>';
        } else {
            html += '<td><select class="form-control input-sm item">' + itemOptions(l.ItemID) + '</select></td>';
        }
        html += '<td class="unit">' + esc(l.UnitName) + '</td>';
        if (cfg.info1Label) html += '<td class="text-right info1">' + fmt(l.Info1) + '</td>';
        if (cfg.info2Label) html += '<td class="text-right info2">' + fmt(l.Info2) + '</td>';
        if (ro) {
            html += '<td class="text-right">' + fmt(l.Qty) + '</td>';
            if (cfg.showRate) html += '<td class="text-right">' + (l.Rate == null ? '' : l.Rate.toFixed(2)) + '</td>';
            html += '<td>' + esc(l.Remarks) + '</td>';
        } else {
            html += '<td><input type="number" step="any" class="form-control input-sm qty" value="' + (l.Qty == null || l.Qty === '' ? '' : l.Qty) + '"/></td>';
            if (cfg.showRate) html += '<td><input type="number" step="any" min="0" class="form-control input-sm rate" value="' + (l.Rate == null ? '' : l.Rate) + '"/></td>';
            html += '<td><input type="text" maxlength="300" class="form-control input-sm rem" value="' + esc(l.Remarks) + '"/></td>';
            html += '<td><button type="button" class="btn btn-xs btn-danger rm" title="Remove"><i class="fa fa-trash"></i></button></td>';
        }
        tr.html(html);
        $tb.append(tr);
        renumber();
        if (!l.ItemName && !ro) onItemChange(tr);
        updateDiff(tr);
        return tr;
    }

    function onItemChange(tr) {
        var $s = tr.find('select.item');
        if (!$s.length) return;
        var unit = $s.find('option:selected').data('unit') || '';
        tr.find('td.unit').text(unit);
        refreshStock(tr);
    }

    function refreshStock(tr) {
        if (!stockTarget) return;
        var wh = parseInt(field(cfg.stockField).val(), 10);
        var item = parseInt(tr.find('.item').val(), 10);
        var cell = tr.find('td.' + stockTarget);
        if (!wh || !item) { cell.text(''); return; }
        $.getJSON(cfg.urls.itemStock, { item: item, wh: wh }, function (r) {
            if (r && r.ok) { cell.text(fmt(r.qty)).attr('data-v', r.qty); updateDiff(tr); }
        });
    }

    function updateDiff(tr) {
        if (cfg.docType !== 'pv' || cfg.readOnly) return;
        var sys = num(tr.find('td.info1').attr('data-v') != null ? tr.find('td.info1').attr('data-v') : tr.find('td.info1').text().replace(/,/g, ''));
        var phy = num(tr.find('.qty').val());
        var d = (sys == null || phy == null) ? null : Math.round((phy - sys) * 10000) / 10000;
        tr.find('td.info2').text(d == null ? '' : fmt(d)).css('color', d == null || d === 0 ? '' : (d < 0 ? '#dd4b39' : '#00a65a'));
    }

    function refreshAllStock() { $tb.find('tr').each(function () { refreshStock($(this)); }); }

    // ---- build rows from server data
    $.each(cfg.lines || [], function (_, l) { addRow(l); });
    if (!cfg.readOnly && $tb.find('tr').length === 0 && cfg.docType !== 'issue') addRow();
    if (!cfg.readOnly && cfg.docType === 'issue' && $tb.find('tr').length === 0 && !field('ReqID').val()) addRow();
    $tb.find('tr').each(function () { updateDiff($(this)); });

    $('#btnAdd').on('click', function () { addRow(); });
    $tb.on('click', '.rm', function () { $(this).closest('tr').remove(); renumber(); });
    $tb.on('change', 'select.item', function () { onItemChange($(this).closest('tr')); });
    $tb.on('input', '.qty', function () { updateDiff($(this).closest('tr')); });
    if (stockTarget) field(cfg.stockField).on('change', refreshAllStock);

    // ---- Physical verification: load every item that has stock in the warehouse
    $('#btnLoadWH').on('click', function () {
        var wh = parseInt(field('WarehouseID').val(), 10);
        if (!wh) { show('danger', 'Select a warehouse first.'); return; }
        $.getJSON(cfg.urls.whItems, { wh: wh }, function (r) {
            $tb.empty();
            $.each(r.lines || [], function (_, l) {
                var tr = addRow({ ItemID: l.ItemID, ItemName: l.ItemName, UnitName: l.UnitName, Qty: '', Info1: l.Info1 });
                tr.find('td.info1').attr('data-v', l.Info1);
                tr.find('select.item').val(l.ItemID);
            });
            // addRow with ItemName set uses hidden item, so make sure ids stay selectable
            if (!(r.lines || []).length) show('info', 'No stock records in this warehouse. Add items manually.');
        });
    });

    // ---- Issue: against requisition / work order
    if (cfg.docType === 'issue' && !cfg.readOnly) {
        var $req = field('ReqID'), $wo = field('WorkOrderID');
        function toggleWO() { $('#btnLoadWO').toggle(!$req.val() && !!$wo.val()); }
        function loadReq() {
            var id = $req.val();
            toggleWO();
            if (!id) { lockedByRef = false; $('#btnAdd').show(); if (!$tb.find('tr').length) addRow(); return; }
            $.getJSON(cfg.urls.mrLines, { id: id }, function (r) {
                if (!r.ok) { show('danger', r.message); return; }
                lockedByRef = true; $('#btnAdd').hide();
                field('WarehouseID').val(r.warehouseId || '');
                if (r.workOrderId) $wo.val(r.workOrderId);
                $tb.empty();
                $.each(r.lines, function (_, l) { addRow(l); });
                if (!r.lines.length) show('info', 'Nothing pending on this requisition.');
            });
        }
        $req.on('change', loadReq);
        $wo.on('change', toggleWO);
        $('#btnLoadWO').on('click', function () {
            $.getJSON(cfg.urls.woLines, { id: $wo.val() }, function (r) {
                $tb.empty();
                $.each(r.lines || [], function (_, l) { addRow(l); });
                refreshAllStock();
            });
        });
        if ($req.val() && $tb.find('tr').length === 0) loadReq(); else toggleWO();
    }

    // ---- collect + validate
    function collect() {
        var m = { Id: cfg.id, Lines: [] };
        $.each(cfg.fields, function (_, f) {
            if (f.type === 'readonly') return;
            var v = field(f.name).val();
            if (v === '' || v == null) {
                v = (f.name === 'WarehouseID' || f.name === 'ToWarehouseID' || f.name === 'PlannedQty') ? 0 : null;
            }
            m[f.name] = v;
        });
        return m;
    }

    function validate(m) {
        var errs = [];
        $.each(cfg.fields, function (_, f) {
            if (f.required && !field(f.name).val()) errs.push(f.label + ' is required.');
        });
        var seen = {};
        $tb.find('tr').each(function (i) {
            var tr = $(this), n = i + 1;
            var item = parseInt(tr.find('.item').val(), 10);
            var qty = num(tr.find('.qty').val());
            if (!item) { errs.push('Row ' + n + ': select an item.'); return; }
            if (seen[item] && cfg.docType !== 'issue') errs.push('Row ' + n + ': item is already added.');
            seen[item] = true;
            if (qty == null) errs.push('Row ' + n + ': enter ' + cfg.qtyLabel.toLowerCase() + '.');
            else if (cfg.allowNegative && qty === 0) errs.push('Row ' + n + ': quantity cannot be zero.');
            else if (!cfg.allowNegative && !cfg.allowZero && qty <= 0) errs.push('Row ' + n + ': quantity must be greater than zero.');
            else if (cfg.allowZero && qty < 0) errs.push('Row ' + n + ': quantity cannot be negative.');
            m.Lines.push({ ItemID: item, Qty: qty, Rate: cfg.showRate ? num(tr.find('.rate').val()) : null, Remarks: tr.find('.rem').val() || null, RefID: tr.attr('data-ref') ? parseInt(tr.attr('data-ref'), 10) : null });
        });
        if ($tb.find('tr').length === 0) errs.push('Add at least one item.');
        return errs;
    }

    function post(url, data, btn) {
        data.__RequestVerificationToken = token;
        if (btn) btn.prop('disabled', true);
        $.ajax({ url: url, type: 'POST', data: data, dataType: 'json' })
            .done(function (r) {
                if (r.ok) {
                    show('success', r.message);
                    setTimeout(function () { window.location.href = r.redirect; }, 700);
                } else {
                    show('danger', r.message);
                    if (btn) btn.prop('disabled', false);
                }
            })
            .fail(function () {
                show('danger', 'Request failed. Your session may have expired - please reload and log in again.');
                if (btn) btn.prop('disabled', false);
            });
    }

    $('#btnSave').on('click', function () {
        $('#msg').empty();
        var m = collect(), errs = validate(m);
        if (errs.length) { show('danger', errs.join(' ')); return; }
        post(cfg.saveUrl, { model: JSON.stringify(m) }, $(this));
    });

    $('#btnApprove').on('click', function () {
        post(cfg.urls.approve, { id: cfg.id, action: 'Approved', remarks: $('#apprRemarks').val() }, $(this));
    });
    $('#btnReject').on('click', function () {
        if (!$('#apprRemarks').val().trim()) { show('danger', 'Rejection reason is required.'); return; }
        post(cfg.urls.approve, { id: cfg.id, action: 'Rejected', remarks: $('#apprRemarks').val() }, $(this));
    });
    $('#btnPost').on('click', function () {
        if (!confirm('Post this verification? Stock will be adjusted to the counted quantities. This cannot be undone.')) return;
        post(cfg.urls.post, { id: cfg.id }, $(this));
    });
})(jQuery);
