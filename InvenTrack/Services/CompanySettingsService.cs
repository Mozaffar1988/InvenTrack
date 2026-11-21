using System;
using System.Configuration;
using System.Data;
using System.Data.SqlClient;
using System.Web;
using System.Web.Caching;
using InvenTrack.Models.Settings;

namespace InvenTrack.Services
{
    /// <summary>
    /// Reads company settings once and keeps them in HttpRuntime.Cache.
    /// Call <see cref="Save"/> to update the database; it refreshes the cache.
    /// Views use <c>CompanySettingsService.Current</c>.
    /// </summary>
    public static class CompanySettingsService
    {
        private const string CacheKey = "InvenTrack.CompanySettings";
        private static readonly object Sync = new object();

        private static string ConnectionString
        {
            get { return ConfigurationManager.ConnectionStrings["InvenTrackConnection"].ConnectionString; }
        }

        /// <summary>Current settings (cached for 1 hour, refreshed after every save).</summary>
        public static CompanySettings Current
        {
            get
            {
                var cached = HttpRuntime.Cache[CacheKey] as CompanySettings;
                if (cached != null) return cached;

                lock (Sync)
                {
                    cached = HttpRuntime.Cache[CacheKey] as CompanySettings;
                    if (cached != null) return cached;

                    CompanySettings loaded;
                    try
                    {
                        loaded = Load() ?? CompanySettings.Defaults();
                        Store(loaded, TimeSpan.FromHours(1));
                    }
                    catch (Exception)
                    {
                        // Database not reachable yet (e.g. first setup): show defaults,
                        // retry after a short delay instead of caching the failure for an hour.
                        loaded = CompanySettings.Defaults();
                        Store(loaded, TimeSpan.FromSeconds(30));
                    }
                    return loaded;
                }
            }
        }

        /// <summary>Drops the cached copy; the next read goes to the database.</summary>
        public static void Refresh()
        {
            HttpRuntime.Cache.Remove(CacheKey);
        }

        /// <summary>Saves settings. A null LogoPath keeps the current logo.</summary>
        public static void Save(CompanySettings s, int userId)
        {
            using (var con = new SqlConnection(ConnectionString))
            using (var cmd = new SqlCommand("USP_CompanySettings_Save", con))
            {
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.Add("@CompanyName", SqlDbType.NVarChar, 200).Value = s.CompanyName.Trim();
                cmd.Parameters.Add("@ShortName", SqlDbType.NVarChar, 20).Value = s.ShortName.Trim();
                cmd.Parameters.Add("@Address", SqlDbType.NVarChar, 500).Value = DbValue(s.Address);
                cmd.Parameters.Add("@Phone", SqlDbType.NVarChar, 50).Value = DbValue(s.Phone);
                cmd.Parameters.Add("@Email", SqlDbType.NVarChar, 150).Value = DbValue(s.Email);
                cmd.Parameters.Add("@Website", SqlDbType.NVarChar, 200).Value = DbValue(s.Website);
                cmd.Parameters.Add("@LogoPath", SqlDbType.NVarChar, 300).Value = DbValue(s.LogoPath);
                cmd.Parameters.Add("@Currency", SqlDbType.NVarChar, 10).Value = s.Currency.Trim().ToUpperInvariant();
                cmd.Parameters.Add("@UpdatedBy", SqlDbType.Int).Value = userId > 0 ? (object)userId : DBNull.Value;
                con.Open();
                cmd.ExecuteNonQuery();
            }

            Refresh();
        }

        private static CompanySettings Load()
        {
            using (var con = new SqlConnection(ConnectionString))
            using (var cmd = new SqlCommand("USP_CompanySettings_Get", con))
            {
                cmd.CommandType = CommandType.StoredProcedure;
                con.Open();
                using (var dr = cmd.ExecuteReader())
                {
                    if (!dr.Read()) return null;
                    return new CompanySettings
                    {
                        Id = Convert.ToInt32(dr["Id"]),
                        CompanyName = Convert.ToString(dr["CompanyName"]),
                        ShortName = Convert.ToString(dr["ShortName"]),
                        Address = Text(dr["Address"]),
                        Phone = Text(dr["Phone"]),
                        Email = Text(dr["Email"]),
                        Website = Text(dr["Website"]),
                        LogoPath = Text(dr["LogoPath"]),
                        Currency = Convert.ToString(dr["Currency"]),
                        UpdatedAt = dr["UpdatedAt"] == DBNull.Value ? (DateTime?)null : Convert.ToDateTime(dr["UpdatedAt"])
                    };
                }
            }
        }

        private static void Store(CompanySettings s, TimeSpan duration)
        {
            HttpRuntime.Cache.Insert(CacheKey, s, null, DateTime.UtcNow.Add(duration), Cache.NoSlidingExpiration);
        }

        private static string Text(object v)
        {
            return v == DBNull.Value ? null : Convert.ToString(v);
        }

        private static object DbValue(string v)
        {
            return string.IsNullOrWhiteSpace(v) ? (object)DBNull.Value : v.Trim();
        }
    }
}
