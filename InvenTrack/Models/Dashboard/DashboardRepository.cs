using System;
using System.Collections.Generic;
using System.Data;
using System.Data.SqlClient;
using System.Linq;
using System.Reflection;

namespace InvenTrack.Models.Dashboard
{
    /// <summary>
    /// Loads dashboard data with one call to USP_Dashboard_GetData.
    /// </summary>
    public class DashboardRepository
    {
        private readonly string _connectionString;

        public DashboardRepository(string connectionString)
        {
            _connectionString = connectionString;
        }

        public DashboardViewModel Load(long companyId, DateTime? fromDate, DateTime? toDate)
        {
            var model = new DashboardViewModel();
            var ds = new DataSet();

            using (var con = new SqlConnection(_connectionString))
            using (var cmd = new SqlCommand("USP_Dashboard_GetData", con))
            {
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.CommandTimeout = 60;
                cmd.Parameters.Add("@CompanyID", SqlDbType.BigInt).Value = companyId;
                cmd.Parameters.Add("@FromDate", SqlDbType.DateTime).Value =
                    (object)fromDate ?? DBNull.Value;
                cmd.Parameters.Add("@ToDate", SqlDbType.DateTime).Value =
                    (object)toDate ?? DBNull.Value;

                using (var da = new SqlDataAdapter(cmd))
                {
                    da.Fill(ds);
                }
            }

            if (ds.Tables.Count < 9)
                throw new InvalidOperationException(
                    "USP_Dashboard_GetData returned " + ds.Tables.Count +
                    " result sets; 9 expected. Re-run Database/USP_Dashboard_GetData.sql.");

            DataTable kpi = ds.Tables[0];
            if (kpi.Rows.Count > 0)
            {
                model.Kpi = Map<DashboardKpi>(kpi.Rows[0]);
                model.FromDate = Convert.ToDateTime(kpi.Rows[0]["FromDate"]);
                model.ToDate = Convert.ToDateTime(kpi.Rows[0]["ToDate"]);
            }

            model.Trend = MapAll<DashboardMonth>(ds.Tables[1]);
            model.POStatus = MapAll<DashboardPOStatus>(ds.Tables[2]);
            model.TopSuppliers = MapAll<DashboardSupplier>(ds.Tables[3]);
            model.PendingApprovals = MapAll<DashboardPendingPO>(ds.Tables[4]);
            model.PendingRequisitions = MapAll<DashboardPendingRequisition>(ds.Tables[5]);
            model.PendingGRN = MapAll<DashboardPendingGRN>(ds.Tables[6]);
            model.Stock = MapAll<DashboardStock>(ds.Tables[7]);
            model.RecentGRN = MapAll<DashboardRecentGRN>(ds.Tables[8]);

            return model;
        }

        private static List<T> MapAll<T>(DataTable table) where T : new()
        {
            return table.Rows.Cast<DataRow>().Select(Map<T>).ToList();
        }

        /// <summary>Copies columns into properties with the same name.</summary>
        private static T Map<T>(DataRow row) where T : new()
        {
            var item = new T();

            foreach (PropertyInfo prop in typeof(T).GetProperties())
            {
                if (!prop.CanWrite || !row.Table.Columns.Contains(prop.Name))
                    continue;

                object value = row[prop.Name];
                if (value == DBNull.Value)
                    continue;

                Type target = Nullable.GetUnderlyingType(prop.PropertyType) ?? prop.PropertyType;
                prop.SetValue(item, Convert.ChangeType(value, target));
            }

            return item;
        }
    }
}
