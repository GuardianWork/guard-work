package com.guardwork.backend.common.utils;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.regex.Pattern;

/** Shared checks for the Labor Code corpus. Legacy reports can omit all dated fields. */
public final class LegalCitation {
  private static final Pattern ARTICLE = Pattern.compile("doc:139264:art:[0-9]+[a-zđ]?");
  private static final String SOURCE = "https://vbpl.vn/van-ban/chi-tiet/139264";
  private static final Pattern ANCHOR = Pattern.compile(
      "(?i)[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}");

  private LegalCitation() {}

  public static void sanitizeLinks(JsonNode citation) {
    if (!(citation instanceof ObjectNode object)) return;
    if (!ARTICLE.matcher(object.path("nodeId").asText()).matches()
        || !SOURCE.equals(object.path("sourceUrl").textValue())) {
      object.remove("sourceUrl");
      object.remove("htmlId");
    } else if (object.hasNonNull("htmlId") && !ANCHOR.matcher(object.path("htmlId").asText()).matches()) {
      object.remove("htmlId");
    }
  }

  public static boolean validFor(JsonNode citation, LocalDate day) {
    sanitizeLinks(citation);
    // Only available text may appear as a quotation. Other statuses belong in warnings.
    if (citation.has("availability") && !"AVAILABLE".equals(citation.path("availability").textValue()))
      return false;
    String article = citation.path("nodeId").asText();
    if ((citation.has("availability") || citation.has("versionId") || citation.has("versionValidFrom")
        || citation.has("versionValidTo")) && !ARTICLE.matcher(article).matches()) return false;
    try {
      if (citation.has("versionId")) {
        String version = citation.path("versionId").asText();
        if (!version.equals(article)) {
          if (!version.startsWith(article + "@")) return false;
          if (parseDay(version.substring(article.length() + 1)).isAfter(day)) return false;
        }
      }
      if (!citation.hasNonNull("versionValidFrom")) return !citation.hasNonNull("versionValidTo");
      return !parseDay(citation.get("versionValidFrom").asText()).isAfter(day)
          && (!citation.hasNonNull("versionValidTo")
              || day.isBefore(parseDay(citation.get("versionValidTo").asText())));
    } catch (DateTimeParseException invalidDate) {
      return false;
    }
  }

  private static LocalDate parseDay(String value) {
    if (!value.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}"))
      throw new DateTimeParseException("Expected ISO calendar date", value, 0);
    return LocalDate.parse(value);
  }
}
