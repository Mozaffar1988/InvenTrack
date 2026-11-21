/* =====================================================================
   InvenTrack - 01 Schema
   Tables, keys, indexes, table types, views and required reference data.

   Run against InvenTrackDB only:
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 01_create_schema.sql

   Order of scripts: 00 -> 01 -> 02 -> 03
   Requires SQL Server 2016 or later.
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- required: procedures use XML methods
GO

/* ---- Safety guard: only ever run inside InvenTrackDB ---- */
IF DB_NAME() <> N'InvenTrackDB'
BEGIN
    RAISERROR(N'Wrong database: connect to InvenTrackDB (sqlcmd -d InvenTrackDB). Nothing will be executed.', 16, 1);
    SET NOEXEC ON;   -- every following batch is skipped
END
GO

/* =====================================================================
   1. COMPANY & SECURITY
   ===================================================================== */

-- Branding shown on every page, printout and export (single row, Id = 1)
CREATE TABLE dbo.CompanySettings (
    Id           int            NOT NULL CONSTRAINT PK_CompanySettings PRIMARY KEY,
    CompanyName  nvarchar(200)  NOT NULL,
    ShortName    nvarchar(20)   NOT NULL,
    Address      nvarchar(500)  NULL,
    Phone        nvarchar(50)   NULL,
    Email        nvarchar(150)  NULL,
    Website      nvarchar(200)  NULL,
    LogoPath     nvarchar(300)  NULL,
    Currency     nvarchar(10)   NOT NULL CONSTRAINT DF_CompanySettings_Currency DEFAULT (N'BDT'),
    UpdatedAt    datetime       NOT NULL CONSTRAINT DF_CompanySettings_UpdatedAt DEFAULT (GETDATE()),
    UpdatedBy    int            NULL,
    CONSTRAINT CK_CompanySettings_SingleRow CHECK (Id = 1)
);

-- Legal entities used by company dropdowns on forms and reports
CREATE TABLE dbo.Company_Setup (
    CompanyID     bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Company_Setup PRIMARY KEY,
    CompanyCode   varchar(20)  NULL,
    CompanyName   varchar(200) NULL,
    Address       varchar(500) NULL,
    IsActive      bit          NULL DEFAULT (1),
    CreationDate  datetime     NULL DEFAULT (GETDATE())
);

CREATE TABLE dbo.CompanyInfo (
    CompanyID    numeric(18,0) NOT NULL CONSTRAINT PK_CompanyInfo PRIMARY KEY,
    Companyname  varchar(255)  NOT NULL,
    Address      varchar(255)  NULL,
    Telephone    varchar(50)   NULL,
    Email        varchar(150)  NULL,
    VATNo        varchar(50)   NULL,
    BIN          varchar(50)   NULL
);

CREATE TABLE dbo.Business_Setup (
    BusinessID     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Business_Setup PRIMARY KEY,
    BusinessCode   varchar(20)  NOT NULL,
    BusinessName   varchar(200) NOT NULL,
    ShortName      varchar(100) NULL,
    CompanyID      bigint       NULL,
    Address        varchar(500) NULL,
    ContactPerson  varchar(100) NULL,
    MobileNo       varchar(50)  NULL,
    EmailAddress   varchar(100) NULL,
    BINNo          varchar(50)  NULL,
    TINNo          varchar(50)  NULL,
    IsActive       bit          NULL DEFAULT (1),
    CreationDate   datetime     NULL DEFAULT (GETDATE()),
    CreatedBy      int          NULL,
    CONSTRAINT FK_Business_Setup_Company FOREIGN KEY (CompanyID) REFERENCES dbo.Company_Setup (CompanyID)
);

CREATE TABLE dbo.SEC_Role (
    RoleID       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_SEC_Role PRIMARY KEY,
    RoleName     varchar(100) NOT NULL,
    IsActive     bit          NULL DEFAULT (1),
    CreatedBy    int          NULL,
    CreatedDate  datetime     NULL DEFAULT (GETDATE()),
    CONSTRAINT UQ_SEC_Role_RoleName UNIQUE (RoleName)
);

CREATE TABLE dbo.SEC_Menu (
    MenuID        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_SEC_Menu PRIMARY KEY,
    MenuName      varchar(200) NULL,
    MenuURL       varchar(500) NULL,
    ParentMenuID  int          NULL,
    MenuOrder     int          NULL,
    IconClass     varchar(100) NULL,
    IsActive      bit          NULL DEFAULT (1),
    CONSTRAINT FK_SEC_Menu_Parent FOREIGN KEY (ParentMenuID) REFERENCES dbo.SEC_Menu (MenuID)
);

CREATE TABLE dbo.SEC_RolePermission (
    PermissionID  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_SEC_RolePermission PRIMARY KEY,
    RoleID        int NULL,
    MenuID        int NULL,
    CanView       bit NULL DEFAULT (0),
    CanAdd        bit NULL DEFAULT (0),
    CanEdit       bit NULL DEFAULT (0),
    CanDelete     bit NULL DEFAULT (0),
    CanApprove    bit NULL DEFAULT (0),
    CONSTRAINT FK_SEC_RolePermission_Role FOREIGN KEY (RoleID) REFERENCES dbo.SEC_Role (RoleID),
    CONSTRAINT FK_SEC_RolePermission_Menu FOREIGN KEY (MenuID) REFERENCES dbo.SEC_Menu (MenuID)
);

-- Password = SHA-256 hex of (PasswordSalt + plain password), computed in SQL Server
CREATE TABLE dbo.User_Setup (
    ID                   smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_User_Setup PRIMARY KEY,
    UserName             varchar(50)  NOT NULL,
    Password             varchar(128) NOT NULL,
    PasswordSalt         varchar(64)  NOT NULL,
    DomainID             tinyint      NOT NULL,
    Status               tinyint      NOT NULL,
    SubDomainID          int          NULL,
    CompanyID            bigint       NULL,
    Login                bit          NULL,
    UserLanguageID       smallint     NULL,
    LoggingStatus        bit          NULL,
    FullName             varchar(50)  NULL,
    BusinessID           int          NULL,
    CurrentIP            varchar(50)  NULL,
    EmailAddress         varchar(70)  NULL,
    UserCode             varchar(6)   NULL,
    GatePass_Approval    bit          NULL,
    GatePass_CheckOut    bit          NULL,
    GatePass_MarkOut     bit          NULL,
    GatePass_CompanyID   int          NULL,
    TransactionDate      datetime     NULL,
    LastLoginTime        datetime     NULL,
    CreationDate         datetime     NULL DEFAULT (GETDATE()),
    EmpID                int          NULL,
    FailedLoginCount     int          NULL DEFAULT (0),
    LastFailedLoginDate  datetime     NULL,
    IsBlocked            bit          NULL DEFAULT (0),
    SessionEndTime       datetime     NULL,
    RoleID               int          NULL,
    CONSTRAINT UQ_User_Setup_UserName UNIQUE (UserName)
);

CREATE TABLE dbo.SEC_AuditLog (
    AuditID     bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_SEC_AuditLog PRIMARY KEY,
    TableName   varchar(200) NULL,
    ActionType  varchar(50)  NULL,
    RecordID    varchar(100) NULL,
    OldValue    xml          NULL,
    NewValue    xml          NULL,
    ActionBy    int          NULL,
    ActionDate  datetime     NULL DEFAULT (GETDATE()),
    IPAddress   varchar(100) NULL
);
GO

/* =====================================================================
   2. MASTER DATA
   ===================================================================== */

CREATE TABLE dbo.ACC_Head (
    HeadID            bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ACC_Head PRIMARY KEY,
    HeadCode          varchar(50)  NULL,
    HeadName          varchar(300) NULL,
    ParentHeadID      bigint       NULL,
    HeadType          varchar(50)  NULL,
    IsControlAccount  bit          NULL DEFAULT (0),
    CompanyID         bigint       NULL,
    IsActive          bit          NULL DEFAULT (1),
    CreationDate      datetime     NULL DEFAULT (GETDATE())
);

CREATE TABLE dbo.Item_Category (
    ID            int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Item_Category PRIMARY KEY,
    CategoryName  varchar(100) NULL,
    Status        bit          NULL DEFAULT (1)
);

CREATE TABLE dbo.Item_Unit (
    Id        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Item_Unit PRIMARY KEY,
    UnitName  varchar(100) NOT NULL,
    CONSTRAINT UQ_Item_Unit_UnitName UNIQUE (UnitName)
);

CREATE TABLE dbo.Item_Setup (
    ID            int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Item_Setup PRIMARY KEY,
    ItemCode      varchar(50)    NOT NULL,
    ItemName      varchar(300)   NOT NULL,
    CategoryID    int            NOT NULL,
    UnitID        int            NOT NULL,
    PurchaseRate  decimal(18,4)  NULL DEFAULT (0),
    SalesRate     decimal(18,4)  NULL DEFAULT (0),
    MinimumStock  decimal(18,4)  NULL DEFAULT (0),
    MaximumStock  decimal(18,4)  NULL DEFAULT (0),
    ReOrderLevel  decimal(18,4)  NULL DEFAULT (0),
    OpeningStock  decimal(18,4)  NULL DEFAULT (0),
    StockType     varchar(50)    NULL,
    Remarks       varchar(500)   NULL,
    Status        bit            NULL DEFAULT (1),
    CreationDate  datetime       NULL DEFAULT (GETDATE()),
    CreatedBy     int            NULL,
    CONSTRAINT FK_Item_Setup_Category FOREIGN KEY (CategoryID) REFERENCES dbo.Item_Category (ID),
    CONSTRAINT FK_Item_Setup_Unit     FOREIGN KEY (UnitID)     REFERENCES dbo.Item_Unit (Id)
);

CREATE TABLE dbo.Warehouse_Setup (
    ID             int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Warehouse_Setup PRIMARY KEY,
    WarehouseCode  varchar(50)  NOT NULL,
    WarehouseName  varchar(200) NOT NULL,
    WarehouseType  varchar(100) NULL,
    Address        varchar(500) NULL,
    ContactPerson  varchar(200) NULL,
    MobileNo       varchar(50)  NULL,
    CompanyID      bigint       NULL,
    Status         bit          NULL DEFAULT (1),
    CreationDate   datetime     NULL DEFAULT (GETDATE()),
    CreatedBy      int          NULL,
    CONSTRAINT FK_Warehouse_Setup_Company FOREIGN KEY (CompanyID) REFERENCES dbo.Company_Setup (CompanyID)
);

CREATE TABLE dbo.Supplier_Setup (
    SupplierID      bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Supplier_Setup PRIMARY KEY,
    SupplierCode    varchar(30)    NULL,
    SupplierName    varchar(300)   NULL,
    ContactPerson   varchar(200)   NULL,
    MobileNo        varchar(50)    NULL,
    EmailAddress    varchar(100)   NULL,
    Address         varchar(500)   NULL,
    CompanyID       bigint         NULL,
    APHeadID        bigint         NULL,
    CreditLimit     decimal(18,2)  NULL DEFAULT (0),
    OpeningBalance  decimal(18,2)  NULL DEFAULT (0),
    IsActive        bit            NULL DEFAULT (1),
    CreationDate    datetime       NULL DEFAULT (GETDATE()),
    CreatedBy       int            NULL,
    Prefix          varchar(50)    NULL,
    CONSTRAINT FK_Supplier_Setup_Company FOREIGN KEY (CompanyID) REFERENCES dbo.Company_Setup (CompanyID),
    CONSTRAINT FK_Supplier_Setup_APHead  FOREIGN KEY (APHeadID)  REFERENCES dbo.ACC_Head (HeadID)
);

CREATE TABLE dbo.Buyer_Setup (
    ID               int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Buyer_Setup PRIMARY KEY,
    Description      varchar(50)  NOT NULL,
    ContactPerson    varchar(50)  NULL,
    Country          varchar(50)  NULL,
    Address          varchar(255) NULL,
    TelNo            char(50)     NULL,
    Telno2           char(50)     NULL,
    Fax              char(50)     NULL,
    InspectingAgent  varchar(50)  NULL,
    Email            varchar(50)  NULL,
    Prefix           varchar(5)   NULL,
    Status           tinyint      NOT NULL,
    LabDipApproval   int          NULL,
    CompanyAssoc     int          NULL,
    HeadUser         int          NULL,
    CreationDate     datetime     NULL,
    OrderUnlock      int          NULL,
    IsShow           int          NULL
);

CREATE TABLE dbo.tbl_Currency_Setup (
    ID            bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_tbl_Currency_Setup PRIMARY KEY,
    countryName   char(500) NULL,
    currencyName  char(100) NULL,
    Symbol        char(10)  NULL,
    ShortName     varchar(50) NULL,
    Status        tinyint   NULL,
    CreatedBy     int       NULL
);

CREATE TABLE dbo.CMBL_PaymentMode (
    PMID           int IDENTITY(1,1) NOT NULL CONSTRAINT PK_CMBL_PaymentMode PRIMARY KEY,
    PMDescription  varchar(50) NOT NULL,
    CompanyID      int         NOT NULL
);

CREATE TABLE dbo.CMBL_PaymentTerm (
    PTID           int IDENTITY(1,1) NOT NULL CONSTRAINT PK_CMBL_PaymentTerm PRIMARY KEY,
    PTDescription  varchar(50) NOT NULL,
    CompanyID      int         NOT NULL,
    NoOfDays       int         NULL,
    IsDisplay      bit         NULL
);

CREATE TABLE dbo.CMBL_POType (
    PoTypeId  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_CMBL_POType PRIMARY KEY,
    Name      varchar(50) NULL
);

CREATE TABLE dbo.DocumentType (
    DocumentTypeID    int          NOT NULL CONSTRAINT PK_DocumentType PRIMARY KEY,
    DocumentTypeName  varchar(100) NULL,
    ShortName         varchar(20)  NULL
);

CREATE TABLE dbo.MST_DocumentNumber (
    DocID      int IDENTITY(1,1) NOT NULL CONSTRAINT PK_MST_DocumentNumber PRIMARY KEY,
    DocType    varchar(100) NULL,
    Prefix     varchar(20)  NULL,
    RunningNo  int          NULL,
    YearWise   bit          NULL DEFAULT (1)
);

CREATE TABLE dbo.MST_ProductionLine (
    LineID       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_MST_ProductionLine PRIMARY KEY,
    LineName     varchar(200) NULL,
    Description  varchar(500) NULL,
    IsActive     bit          NULL DEFAULT (1)
);

CREATE TABLE dbo.MST_Machine (
    MachineID        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_MST_Machine PRIMARY KEY,
    MachineCode      varchar(100)  NULL,
    MachineName      varchar(300)  NULL,
    LineID           int           NULL,
    CapacityPerHour  decimal(18,2) NULL,
    IsActive         bit           NULL DEFAULT (1),
    CONSTRAINT FK_MST_Machine_Line FOREIGN KEY (LineID) REFERENCES dbo.MST_ProductionLine (LineID)
);
GO

/* =====================================================================
   3. PROCUREMENT: REQUISITION -> PURCHASE ORDER -> GRN
   ===================================================================== */

CREATE TABLE dbo.INV_WorkOrder (
    WorkOrderID   bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_WorkOrder PRIMARY KEY,
    WONo          varchar(50)    NOT NULL,
    WODate        datetime       NOT NULL,
    ProductName   varchar(300)   NOT NULL,
    LineID        int            NULL,
    PlannedQty    decimal(18,4)  NOT NULL DEFAULT (0),
    StartDate     datetime       NULL,
    EndDate       datetime       NULL,
    Status        varchar(30)    NOT NULL DEFAULT ('Planned'),
    Remarks       varchar(500)   NULL,
    CompanyID     bigint         NULL,
    CreatedBy     int            NULL,
    CreationDate  datetime       NOT NULL DEFAULT (GETDATE()),
    ModifiedBy    int            NULL,
    ModifiedDate  datetime       NULL,
    CONSTRAINT UQ_INV_WorkOrder_WONo UNIQUE (WONo)
);

CREATE TABLE dbo.Requisition (
    ID               bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Requisition PRIMARY KEY,
    ReqNo            varchar(50)  NULL,
    ReqDate          datetime     NULL,
    WarehouseID      int          NULL,
    Remarks          varchar(500) NULL,
    Status           varchar(50)  NULL,
    CreationDate     datetime     NULL DEFAULT (GETDATE()),
    CreatedBy        int          NULL,
    CompanyID        int          NULL,
    WorkOrderID      bigint       NULL,
    ApprovedBy       int          NULL,
    ApprovalDate     datetime     NULL,
    ApprovalRemarks  varchar(500) NULL,
    ModifiedBy       int          NULL,
    ModifiedDate     datetime     NULL,
    CONSTRAINT FK_Requisition_Warehouse FOREIGN KEY (WarehouseID) REFERENCES dbo.Warehouse_Setup (ID),
    CONSTRAINT FK_Requisition_WorkOrder FOREIGN KEY (WorkOrderID) REFERENCES dbo.INV_WorkOrder (WorkOrderID)
);

CREATE TABLE dbo.RequisitionDetail (
    ID         bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_RequisitionDetail PRIMARY KEY,
    ReqID      bigint        NULL,
    ItemID     int           NULL,
    UnitID     int           NULL,
    Quantity   decimal(18,4) NULL,
    Remarks    varchar(300)  NULL,
    IssuedQty  decimal(18,4) NOT NULL DEFAULT (0),
    CONSTRAINT FK_RequisitionDetail_Requisition FOREIGN KEY (ReqID)  REFERENCES dbo.Requisition (ID),
    CONSTRAINT FK_RequisitionDetail_Item        FOREIGN KEY (ItemID) REFERENCES dbo.Item_Setup (ID),
    CONSTRAINT FK_RequisitionDetail_Unit        FOREIGN KEY (UnitID) REFERENCES dbo.Item_Unit (Id)
);

CREATE TABLE dbo.POMaster (
    POID             bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_POMaster PRIMARY KEY,
    PONo             varchar(50)    NOT NULL,
    PODate           datetime       NOT NULL,
    SupplierID       bigint         NOT NULL,
    WarehouseID      int            NULL,
    CurrencyID       bigint         NULL,
    CurrencyRate     money          NULL,
    PaymentTermID    int            NULL,
    PaymentModeID    int            NULL,
    POTypeID         int            NULL,
    Remarks          varchar(500)   NULL,
    TotalAmount      decimal(18,4)  NULL,
    Status           varchar(50)    NULL,
    POCreatedBy      int            NULL,
    CreationDate     datetime       NULL DEFAULT (GETDATE()),
    ApprovedBy       int            NULL,
    ApprovalDate     datetime       NULL,
    ApprovalRemarks  varchar(500)   NULL,
    CompanyID        int            NULL,
    CONSTRAINT FK_POMaster_Supplier FOREIGN KEY (SupplierID) REFERENCES dbo.Supplier_Setup (SupplierID)
);

CREATE TABLE dbo.PODetail (
    PODetailID  bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_PODetail PRIMARY KEY,
    POID        bigint        NOT NULL,
    ItemID      int           NOT NULL,
    UnitID      int           NOT NULL,
    ReqQty      decimal(18,4) NULL,
    POQty       decimal(18,4) NULL,
    BalanceQty  decimal(18,4) NULL,
    Rate        decimal(18,4) NULL,
    Amount      decimal(18,4) NULL,
    Remarks     varchar(300)  NULL,
    CONSTRAINT FK_PODetail_POMaster FOREIGN KEY (POID)   REFERENCES dbo.POMaster (POID),
    CONSTRAINT FK_PODetail_Item     FOREIGN KEY (ItemID) REFERENCES dbo.Item_Setup (ID)
);

-- Links PO lines back to the requisition lines they fulfil
CREATE TABLE dbo.PODetailRequisition (
    ID                  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_PODetailRequisition PRIMARY KEY,
    PODetailID          bigint NOT NULL,
    ReqDetailID         bigint NOT NULL,
    ReqQuantity         float  NOT NULL,
    ReqID               bigint NULL,
    Utilization         float  NULL,
    YRNVersionNo        int    NULL,
    AdditionalQuantity  float  NULL,
    POID                bigint NULL,
    CONSTRAINT FK_PODetailRequisition_PODetail  FOREIGN KEY (PODetailID)  REFERENCES dbo.PODetail (PODetailID),
    CONSTRAINT FK_PODetailRequisition_ReqDetail FOREIGN KEY (ReqDetailID) REFERENCES dbo.RequisitionDetail (ID)
);

CREATE TABLE dbo.GRNMaster (
    GRNID         bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_GRNMaster PRIMARY KEY,
    GRNNo         varchar(50)  NOT NULL,
    GRNDate       datetime     NOT NULL,
    POID          bigint       NOT NULL,
    SupplierID    bigint       NOT NULL,
    VehicleNo     varchar(50)  NULL,
    ChallanNo     varchar(100) NULL,
    InvoiceNo     varchar(100) NULL,
    Remarks       varchar(500) NULL,
    Status        varchar(50)  NULL,
    CreatedBy     int          NULL,
    CreationDate  datetime     NULL,
    ApprovedBy    int          NULL,
    ApprovalDate  datetime     NULL,
    CompanyID     bigint       NULL,
    BusinessID    int          NULL,
    WarehouseID   int          NULL,
    CONSTRAINT FK_GRNMaster_POMaster FOREIGN KEY (POID)       REFERENCES dbo.POMaster (POID),
    CONSTRAINT FK_GRNMaster_Supplier FOREIGN KEY (SupplierID) REFERENCES dbo.Supplier_Setup (SupplierID)
);

CREATE TABLE dbo.GRNDetail (
    GRNDetailID          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_GRNDetail PRIMARY KEY,
    GRNID                bigint        NOT NULL,
    PODetailID           bigint        NULL,
    ItemID               int           NOT NULL,
    UnitID               int           NOT NULL,
    AttributeInstanceID  bigint        NULL,
    POQty                numeric(18,4) NULL,
    PreviousReceivedQty  numeric(18,4) NULL,
    ReceiveQty           numeric(18,4) NOT NULL,
    Rate                 numeric(18,4) NULL,
    Amount               numeric(18,4) NULL,
    LotNo                varchar(50)   NULL,
    BatchNo              varchar(50)   NULL,
    CONSTRAINT FK_GRNDetail_GRNMaster FOREIGN KEY (GRNID)      REFERENCES dbo.GRNMaster (GRNID),
    CONSTRAINT FK_GRNDetail_PODetail  FOREIGN KEY (PODetailID) REFERENCES dbo.PODetail (PODetailID),
    CONSTRAINT FK_GRNDetail_Item      FOREIGN KEY (ItemID)     REFERENCES dbo.Item_Setup (ID)
);
GO

/* =====================================================================
   4. PRODUCTION & STORE: WORK ORDER, ISSUE, TRANSFER, ADJUSTMENT, COUNT
   ===================================================================== */

CREATE TABLE dbo.INV_WorkOrderMaterial (
    ID           bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_WorkOrderMaterial PRIMARY KEY,
    WorkOrderID  bigint        NOT NULL,
    ItemID       int           NOT NULL,
    UnitID       int           NOT NULL,
    PlannedQty   decimal(18,4) NOT NULL,
    IssuedQty    decimal(18,4) NOT NULL DEFAULT (0),
    Remarks      varchar(300)  NULL,
    CONSTRAINT FK_INV_WorkOrderMaterial_WorkOrder FOREIGN KEY (WorkOrderID) REFERENCES dbo.INV_WorkOrder (WorkOrderID),
    CONSTRAINT FK_INV_WorkOrderMaterial_Item      FOREIGN KEY (ItemID)      REFERENCES dbo.Item_Setup (ID)
);

CREATE TABLE dbo.INV_StockIssue (
    IssueID       bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_StockIssue PRIMARY KEY,
    IssueNo       varchar(50)  NOT NULL,
    IssueDate     datetime     NOT NULL,
    WarehouseID   int          NOT NULL,
    ReqID         bigint       NULL,
    WorkOrderID   bigint       NULL,
    IssuedTo      varchar(200) NULL,
    Remarks       varchar(500) NULL,
    Status        varchar(30)  NOT NULL DEFAULT ('Issued'),
    CompanyID     bigint       NULL,
    CreatedBy     int          NULL,
    CreationDate  datetime     NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT UQ_INV_StockIssue_No UNIQUE (IssueNo),
    CONSTRAINT FK_INV_StockIssue_Warehouse FOREIGN KEY (WarehouseID) REFERENCES dbo.Warehouse_Setup (ID)
);

CREATE TABLE dbo.INV_StockIssueDetail (
    ID           bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_StockIssueDetail PRIMARY KEY,
    IssueID      bigint        NOT NULL,
    ReqDetailID  bigint        NULL,
    ItemID       int           NOT NULL,
    UnitID       int           NOT NULL,
    IssueQty     decimal(18,4) NOT NULL,
    Rate         decimal(18,4) NOT NULL DEFAULT (0),
    Amount       decimal(18,4) NOT NULL DEFAULT (0),
    Remarks      varchar(300)  NULL,
    CONSTRAINT FK_INV_StockIssueDetail_Issue FOREIGN KEY (IssueID) REFERENCES dbo.INV_StockIssue (IssueID),
    CONSTRAINT FK_INV_StockIssueDetail_Item  FOREIGN KEY (ItemID)  REFERENCES dbo.Item_Setup (ID)
);

CREATE TABLE dbo.INV_StockTransfer (
    TransferID       bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_StockTransfer PRIMARY KEY,
    TransferNo       varchar(50)  NOT NULL,
    TransferDate     datetime     NOT NULL,
    FromWarehouseID  int          NOT NULL,
    ToWarehouseID    int          NOT NULL,
    Remarks          varchar(500) NULL,
    Status           varchar(30)  NOT NULL DEFAULT ('Completed'),
    CompanyID        bigint       NULL,
    CreatedBy        int          NULL,
    CreationDate     datetime     NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT UQ_INV_StockTransfer_No UNIQUE (TransferNo),
    CONSTRAINT FK_INV_StockTransfer_FromWH FOREIGN KEY (FromWarehouseID) REFERENCES dbo.Warehouse_Setup (ID),
    CONSTRAINT FK_INV_StockTransfer_ToWH   FOREIGN KEY (ToWarehouseID)   REFERENCES dbo.Warehouse_Setup (ID)
);

CREATE TABLE dbo.INV_StockTransferDetail (
    ID          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_StockTransferDetail PRIMARY KEY,
    TransferID  bigint        NOT NULL,
    ItemID      int           NOT NULL,
    UnitID      int           NOT NULL,
    Qty         decimal(18,4) NOT NULL,
    Rate        decimal(18,4) NOT NULL DEFAULT (0),
    Remarks     varchar(300)  NULL,
    CONSTRAINT FK_INV_StockTransferDetail_Transfer FOREIGN KEY (TransferID) REFERENCES dbo.INV_StockTransfer (TransferID),
    CONSTRAINT FK_INV_StockTransferDetail_Item     FOREIGN KEY (ItemID)     REFERENCES dbo.Item_Setup (ID)
);

CREATE TABLE dbo.INV_PhysicalVerification (
    PVID          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_PhysicalVerification PRIMARY KEY,
    PVNo          varchar(50)  NOT NULL,
    PVDate        datetime     NOT NULL,
    WarehouseID   int          NOT NULL,
    Remarks       varchar(500) NULL,
    Status        varchar(30)  NOT NULL DEFAULT ('Draft'),
    AdjID         bigint       NULL,
    CompanyID     bigint       NULL,
    CreatedBy     int          NULL,
    CreationDate  datetime     NOT NULL DEFAULT (GETDATE()),
    PostedBy      int          NULL,
    PostedDate    datetime     NULL,
    CONSTRAINT UQ_INV_PhysicalVerification_No UNIQUE (PVNo),
    CONSTRAINT FK_INV_PhysicalVerification_Warehouse FOREIGN KEY (WarehouseID) REFERENCES dbo.Warehouse_Setup (ID)
);

CREATE TABLE dbo.INV_PhysicalVerificationDetail (
    ID           bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_PhysicalVerificationDetail PRIMARY KEY,
    PVID         bigint        NOT NULL,
    ItemID       int           NOT NULL,
    UnitID       int           NOT NULL,
    SystemQty    decimal(18,4) NOT NULL DEFAULT (0),
    PhysicalQty  decimal(18,4) NOT NULL DEFAULT (0),
    DiffQty      AS (PhysicalQty - SystemQty),
    Remarks      varchar(300)  NULL,
    CONSTRAINT FK_INV_PhysicalVerificationDetail_PV   FOREIGN KEY (PVID)   REFERENCES dbo.INV_PhysicalVerification (PVID),
    CONSTRAINT FK_INV_PhysicalVerificationDetail_Item FOREIGN KEY (ItemID) REFERENCES dbo.Item_Setup (ID)
);

CREATE TABLE dbo.INV_StockAdjustment (
    AdjID         bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_StockAdjustment PRIMARY KEY,
    AdjNo         varchar(50)  NOT NULL,
    AdjDate       datetime     NOT NULL,
    WarehouseID   int          NOT NULL,
    Reason        varchar(200) NULL,
    PVID          bigint       NULL,
    Remarks       varchar(500) NULL,
    Status        varchar(30)  NOT NULL DEFAULT ('Posted'),
    CompanyID     bigint       NULL,
    CreatedBy     int          NULL,
    CreationDate  datetime     NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT UQ_INV_StockAdjustment_No UNIQUE (AdjNo),
    CONSTRAINT FK_INV_StockAdjustment_Warehouse FOREIGN KEY (WarehouseID) REFERENCES dbo.Warehouse_Setup (ID)
);

CREATE TABLE dbo.INV_StockAdjustmentDetail (
    ID       bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_INV_StockAdjustmentDetail PRIMARY KEY,
    AdjID    bigint        NOT NULL,
    ItemID   int           NOT NULL,
    UnitID   int           NOT NULL,
    AdjQty   decimal(18,4) NOT NULL,
    Rate     decimal(18,4) NOT NULL DEFAULT (0),
    Remarks  varchar(300)  NULL,
    CONSTRAINT FK_INV_StockAdjustmentDetail_Adj  FOREIGN KEY (AdjID)  REFERENCES dbo.INV_StockAdjustment (AdjID),
    CONSTRAINT FK_INV_StockAdjustmentDetail_Item FOREIGN KEY (ItemID) REFERENCES dbo.Item_Setup (ID)
);
GO

/* =====================================================================
   5. STOCK LEDGER
   Every stock movement is one row: +qty = IN, -qty = OUT.
   DocumentTypeID: 22 GRN, 23 Issue, 24 Transfer, 25 Adjustment, 26 Opening
   ===================================================================== */

CREATE TABLE dbo.StockTransaction (
    StockTransactionID   bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_StockTransaction PRIMARY KEY,
    DocumentTypeID       int           NULL,
    DocumentNo           bigint        NULL,
    TransactionDate      datetime      NULL,
    DocumentDate         datetime      NULL,
    ItemID               int           NULL,
    AttributeInstanceID  bigint        NULL,
    SupplierID           bigint        NULL,
    UnitID               int           NULL,
    WarehouseID          int           NULL,
    Rate                 numeric(18,4) NULL,
    MovingAverage        numeric(18,4) NULL,
    TransactionQty       numeric(18,4) NULL,
    LotNo                varchar(50)   NULL,
    BatchNo              varchar(50)   NULL,
    Status               int           NULL,
    CompanyID            bigint        NULL,
    BusinessID           int           NULL,
    CreatedBy            int           NULL,
    CreationDate         datetime      NULL,
    CONSTRAINT FK_StockTransaction_DocumentType FOREIGN KEY (DocumentTypeID) REFERENCES dbo.DocumentType (DocumentTypeID),
    CONSTRAINT FK_StockTransaction_Item         FOREIGN KEY (ItemID)         REFERENCES dbo.Item_Setup (ID)
);
GO

/* =====================================================================
   6. INDEXES (foreign keys and common filters)
   ===================================================================== */
CREATE INDEX IX_Item_Setup_Category          ON dbo.Item_Setup (CategoryID);
CREATE INDEX IX_Requisition_ReqDate          ON dbo.Requisition (ReqDate);
CREATE INDEX IX_Requisition_Status           ON dbo.Requisition (Status);
CREATE INDEX IX_RequisitionDetail_ReqID      ON dbo.RequisitionDetail (ReqID);
CREATE INDEX IX_RequisitionDetail_ItemID     ON dbo.RequisitionDetail (ItemID);
CREATE INDEX IX_POMaster_PODate              ON dbo.POMaster (PODate);
CREATE INDEX IX_POMaster_Supplier            ON dbo.POMaster (SupplierID);
CREATE INDEX IX_POMaster_Status              ON dbo.POMaster (Status);
CREATE INDEX IX_PODetail_POID                ON dbo.PODetail (POID);
CREATE INDEX IX_PODetailRequisition_ReqDet   ON dbo.PODetailRequisition (ReqDetailID);
CREATE INDEX IX_PODetailRequisition_PODet    ON dbo.PODetailRequisition (PODetailID);
CREATE INDEX IX_GRNMaster_POID               ON dbo.GRNMaster (POID);
CREATE INDEX IX_GRNMaster_GRNDate            ON dbo.GRNMaster (GRNDate);
CREATE INDEX IX_GRNDetail_GRNID              ON dbo.GRNDetail (GRNID);
CREATE INDEX IX_GRNDetail_PODetailID         ON dbo.GRNDetail (PODetailID);
CREATE INDEX IX_INV_WorkOrderMaterial_WO     ON dbo.INV_WorkOrderMaterial (WorkOrderID);
CREATE INDEX IX_INV_StockIssueDetail_Issue   ON dbo.INV_StockIssueDetail (IssueID);
CREATE INDEX IX_INV_StockTransferDetail_Tr   ON dbo.INV_StockTransferDetail (TransferID);
CREATE INDEX IX_INV_StockAdjustmentDetail_A  ON dbo.INV_StockAdjustmentDetail (AdjID);
CREATE INDEX IX_INV_PVDetail_PVID            ON dbo.INV_PhysicalVerificationDetail (PVID);
CREATE INDEX IX_StockTransaction_Item_WH     ON dbo.StockTransaction (ItemID, WarehouseID) INCLUDE (TransactionQty, Rate, TransactionDate, Status);
CREATE INDEX IX_StockTransaction_Doc         ON dbo.StockTransaction (DocumentTypeID, DocumentNo);
CREATE INDEX IX_StockTransaction_Date        ON dbo.StockTransaction (TransactionDate);
GO

/* =====================================================================
   7. TABLE TYPE (line items passed to the INV_* save procedures)
   ===================================================================== */
CREATE TYPE dbo.INV_LineType AS TABLE (
    ItemID   int           NOT NULL,
    UnitID   int           NULL,
    Qty      decimal(18,4) NOT NULL,
    Rate     decimal(18,4) NULL,
    Remarks  varchar(300)  NULL,
    RefID    bigint        NULL
);
GO

/* =====================================================================
   8. VIEWS
   ===================================================================== */

-- Current stock by item and warehouse (posted ledger rows only)
CREATE VIEW dbo.vw_ItemStockBalance
AS
SELECT
    I.ID            AS ItemID,
    I.ItemCode,
    I.ItemName,
    C.CategoryName,
    U.UnitName,
    W.ID            AS WarehouseID,
    W.WarehouseName,
    SUM(ST.TransactionQty)                             AS StockQty,
    I.ReOrderLevel,
    CASE WHEN ISNULL(I.ReOrderLevel, 0) > 0
              AND SUM(ST.TransactionQty) <= I.ReOrderLevel
         THEN 1 ELSE 0 END                             AS IsBelowReorder
FROM dbo.StockTransaction ST
JOIN dbo.Item_Setup I        ON I.ID = ST.ItemID
LEFT JOIN dbo.Item_Category C ON C.ID = I.CategoryID
LEFT JOIN dbo.Item_Unit U     ON U.Id = I.UnitID
LEFT JOIN dbo.Warehouse_Setup W ON W.ID = ST.WarehouseID
WHERE ISNULL(ST.Status, 1) = 1
GROUP BY I.ID, I.ItemCode, I.ItemName, C.CategoryName, U.UnitName, W.ID, W.WarehouseName, I.ReOrderLevel;
GO

-- Readable stock ledger (one row per movement with document name)
CREATE VIEW dbo.vw_StockLedger
AS
SELECT
    ST.StockTransactionID,
    ST.TransactionDate,
    DT.ShortName                    AS DocType,
    DT.DocumentTypeName,
    ST.DocumentNo,
    I.ItemCode,
    I.ItemName,
    W.WarehouseName,
    CASE WHEN ST.TransactionQty > 0 THEN ST.TransactionQty ELSE 0 END  AS InQty,
    CASE WHEN ST.TransactionQty < 0 THEN -ST.TransactionQty ELSE 0 END AS OutQty,
    ST.Rate,
    ST.LotNo,
    ST.BatchNo
FROM dbo.StockTransaction ST
JOIN dbo.Item_Setup I           ON I.ID = ST.ItemID
LEFT JOIN dbo.DocumentType DT    ON DT.DocumentTypeID = ST.DocumentTypeID
LEFT JOIN dbo.Warehouse_Setup W  ON W.ID = ST.WarehouseID
WHERE ISNULL(ST.Status, 1) = 1;
GO

/* =====================================================================
   9. REQUIRED REFERENCE DATA (the app needs these to work)
   ===================================================================== */

INSERT INTO dbo.CompanySettings (Id, CompanyName, ShortName, Address, Phone, Email, Website, LogoPath, Currency)
VALUES (1, N'Demo Manufacturing Ltd.', N'DML', N'Dhaka, Bangladesh', NULL, NULL, NULL,
        N'~/Content/images/logo-placeholder.svg', N'BDT');

INSERT INTO dbo.DocumentType (DocumentTypeID, DocumentTypeName, ShortName) VALUES
    (22, 'Goods Receive Note', 'GRN'),
    (23, 'Stock Issue',        'SI'),
    (24, 'Stock Transfer',     'ST'),
    (25, 'Stock Adjustment',   'SA'),
    (26, 'Opening Stock',      'OS');

INSERT INTO dbo.SEC_Role (RoleName) VALUES ('Administrator'), ('Store Keeper'), ('Purchase Officer'), ('Viewer');

INSERT INTO dbo.CMBL_POType (Name) VALUES ('Local'), ('Import'), ('Service');

INSERT INTO dbo.CMBL_PaymentMode (PMDescription, CompanyID) VALUES ('Cash', 1), ('Cheque', 1), ('Bank Transfer', 1), ('Mobile Banking', 1);

INSERT INTO dbo.CMBL_PaymentTerm (PTDescription, CompanyID, NoOfDays, IsDisplay) VALUES
    ('Advance', 1, 0, 1), ('Cash on Delivery', 1, 0, 1), ('Net 15 Days', 1, 15, 1), ('Net 30 Days', 1, 30, 1);

INSERT INTO dbo.tbl_Currency_Setup (countryName, currencyName, Symbol, ShortName, Status) VALUES
    ('Bangladesh',    'Taka',      'Tk', 'BDT', 1),
    ('United States', 'US Dollar', '$',  'USD', 1),
    ('European Union','Euro',      'EUR','EUR', 1);
GO

PRINT N'01_create_schema.sql completed.';
GO
