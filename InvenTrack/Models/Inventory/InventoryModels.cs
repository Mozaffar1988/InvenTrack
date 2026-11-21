using System;
using System.Collections.Generic;
using System.Data;

namespace InvenTrack.Models.Inventory
{
    public class Opt
    {
        public string Value { get; set; }
        public string Text { get; set; }
        public string Extra { get; set; }   // e.g. unit name for items
    }

    /// <summary>Search filter shown above a report / list.</summary>
    public class FilterField
    {
        public string Name { get; set; }
        public string Label { get; set; }
        public string Type { get; set; }          // date | text | select | checkbox
        public string Value { get; set; }
        public List<Opt> Options { get; set; }
    }

    /// <summary>Generic list / report page: filter bar + table.</summary>
    public class ReportPage
    {
        public string Title { get; set; }
        public string Subtitle { get; set; }
        public string Action { get; set; }                       // controller action the filter posts (GET) to
        public List<FilterField> Filters { get; set; } = new List<FilterField>();
        public DataTable Data { get; set; }
        public string NewUrl { get; set; }
        public string NewText { get; set; }
        // column -> url pattern, "{0}" is replaced with value of IdColumn of the same row
        public Dictionary<string, string> LinkColumns { get; set; } = new Dictionary<string, string>();
        public string IdColumn { get; set; }
        public List<string> HiddenColumns { get; set; } = new List<string>();
        public List<string> TotalColumns { get; set; } = new List<string>();
        public string StatusColumn { get; set; }                 // rendered as a coloured label
        public string Error { get; set; }
    }

    public class DocField
    {
        public string Name { get; set; }
        public string Label { get; set; }
        public string Type { get; set; }          // date | text | number | select | textarea | readonly
        public string Value { get; set; }
        public bool Required { get; set; }
        public bool ReadOnly { get; set; }
        public int Col { get; set; } = 3;
        public List<Opt> Options { get; set; }
    }

    public class LineVm
    {
        public long? RefID { get; set; }
        public int ItemID { get; set; }
        public string ItemName { get; set; }
        public string UnitName { get; set; }
        public decimal Qty { get; set; }
        public decimal? Rate { get; set; }
        public string Remarks { get; set; }
        public decimal? Info1 { get; set; }
        public decimal? Info2 { get; set; }
    }

    /// <summary>Generic header + lines document form.</summary>
    public class DocPage
    {
        public string Title { get; set; }
        public string DocType { get; set; }       // wo | mr | issue | transfer | adjustment | pv
        public long Id { get; set; }
        public string DocNo { get; set; }
        public string Status { get; set; }
        public bool ReadOnly { get; set; }
        public string SaveUrl { get; set; }
        public string ListUrl { get; set; }
        public string QtyLabel { get; set; } = "Quantity";
        public string Info1Label { get; set; }
        public string Info2Label { get; set; }
        public bool ShowRate { get; set; }
        public bool AllowNegative { get; set; }
        public bool AllowZero { get; set; }
        public bool FixedLines { get; set; }       // lines come from a reference doc: no add/remove item
        public string StockWarehouseField { get; set; }   // header field used to show live stock per line
        public string Note { get; set; }
        public List<DocField> Fields { get; set; } = new List<DocField>();
        public List<LineVm> Lines { get; set; } = new List<LineVm>();
        public List<Opt> Items { get; set; } = new List<Opt>();
        // actions
        public bool CanApprove { get; set; }
        public bool CanPost { get; set; }
        public string ApprovalRemarks { get; set; }
        public string ApprovalInfo { get; set; }
        public bool CanLoadWarehouseItems { get; set; }
    }

    public class LineDto
    {
        public int ItemID { get; set; }
        public decimal Qty { get; set; }
        public decimal? Rate { get; set; }
        public string Remarks { get; set; }
        public long? RefID { get; set; }
    }

    /// <summary>Single payload used by every save action (only the relevant fields are read).</summary>
    public class DocDto
    {
        public long Id { get; set; }
        public DateTime Date { get; set; }
        public int WarehouseID { get; set; }
        public int ToWarehouseID { get; set; }
        public long? WorkOrderID { get; set; }
        public long? ReqID { get; set; }
        public int? LineID { get; set; }
        public string ProductName { get; set; }
        public decimal PlannedQty { get; set; }
        public DateTime? StartDate { get; set; }
        public DateTime? EndDate { get; set; }
        public string Status { get; set; }
        public string Reason { get; set; }
        public string IssuedTo { get; set; }
        public string Remarks { get; set; }
        public List<LineDto> Lines { get; set; } = new List<LineDto>();
    }
}
