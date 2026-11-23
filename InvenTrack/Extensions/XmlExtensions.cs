using System.Xml;

namespace InvenTrack.Extensions
{
    /// <summary>
    /// Null-safe reading of XML returned by "FOR XML" stored procedures.
    /// SQL Server leaves out attributes whose value is NULL, so reading
    /// node.Attributes["X"].Value directly throws NullReferenceException.
    /// </summary>
    public static class XmlExtensions
    {
        /// <summary>
        /// Attribute value, or null when the attribute is missing.
        /// Convert.ToDecimal / ToInt64 of null give 0, so numeric reads stay safe.
        /// </summary>
        public static string Attr(this XmlNode node, string name)
        {
            if (node == null || node.Attributes == null) return null;
            XmlAttribute a = node.Attributes[name];
            return a == null ? null : a.Value;
        }

        /// <summary>Loads XML text; returns null for empty input (no rows found).</summary>
        public static XmlDocument LoadOrNull(string xml)
        {
            if (string.IsNullOrWhiteSpace(xml)) return null;
            var doc = new XmlDocument();
            doc.LoadXml(xml);
            return doc;
        }
    }
}
