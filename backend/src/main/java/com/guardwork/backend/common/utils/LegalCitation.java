package com.guardwork.backend.common.utils;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.regex.Pattern;

/** Shared checks for the Labor Code corpus. Legacy reports can omit all dated fields. */
public final class LegalCitation {
  private static final Pattern ARTICLE = Pattern.compile("doc:([0-9]+):art:[0-9]+[a-zđ]?");
  private static final String SOURCE = "https://vbpl.vn/van-ban/chi-tiet/";
  private static final Pattern ANCHOR = Pattern.compile(
      "(?i)[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}");

  private LegalCitation() {}

  public static void sanitizeLinks(JsonNode citation) {
    if (!(citation instanceof ObjectNode object)) return;
    var article = ARTICLE.matcher(object.path("nodeId").asText());
    if (!article.matches()
        || !(SOURCE + article.group(1)).equals(object.path("sourceUrl").textValue())) {
      object.remove("sourceUrl");
      object.remove("htmlId");
    } else if (object.hasNonNull("htmlId") && !ANCHOR.matcher(object.path("htmlId").asText()).matches()) {
      object.remove("htmlId");
    }
  }

  public static boolean validTimeline(JsonNode report, LocalDate day, boolean chat) {
    if (!report.has("document") && !report.has("historicalReferences")) return true;
    JsonNode doc = report.path("document");
    JsonNode history = report.path("historicalReferences");
    if (!history.isMissingNode() && !history.isArray()) return false;
    try {
      if (!doc.isNull() && !validDocument(doc, day, false)) return false;
      if (chat) {
        if (!matchesDocument(report.path("citations"), doc)) return false;
      } else {
        for (JsonNode finding : report.path("findings"))
          if (!matchesDocument(finding.path("citations"), doc)) return false;
      }
      for (JsonNode ref : history) {
        JsonNode old = ref.path("document"), index = ref.path("index");
        if (doc.isNull() || !validDocument(old, day, true) || old.get("id").equals(doc.get("id"))
            || !"HISTORICAL_ONLY".equals(ref.path("purpose").textValue())
            || !index.isIntegralNumber() || !index.canConvertToInt() || index.asInt() < 0
            || index.asInt() >= (chat ? 1 : report.path("findings").size())
            || !articleOf(ref, old) || !text(ref, "label") || !text(ref, "quote")) return false;
      }
      return true;
    } catch (DateTimeParseException invalid) {
      return false;
    }
  }

  private static boolean text(JsonNode node, String field) {
    return node.path(field).isTextual() && !node.get(field).asText().isBlank();
  }

  private static boolean validDocument(JsonNode doc, LocalDate day, boolean historical) {
    if (!doc.path("id").asText().matches("doc:[0-9]+") || !text(doc, "title") || !text(doc, "number")
        || !doc.has("validTo") || !doc.has("effectiveStatus")
        || !(doc.get("effectiveStatus").isNull() || doc.get("effectiveStatus").isTextual())
        || !"UNVERIFIED".equals(doc.path("applicability").textValue())) return false;
    LocalDate start = parseDay(doc.path("validFrom").asText());
    LocalDate end = doc.hasNonNull("validTo") ? parseDay(doc.get("validTo").asText()) : null;
    return historical ? end != null && start.isBefore(end) && !end.isAfter(day)
        : !day.isBefore(start) && (end == null || day.isBefore(end));
  }

  private static boolean articleOf(JsonNode citation, JsonNode doc) {
    String node = citation.path("nodeId").asText();
    return ARTICLE.matcher(node).matches() && node.startsWith(doc.path("id").asText() + ":art:");
  }

  private static boolean matchesDocument(JsonNode citations, JsonNode doc) {
    for (JsonNode citation : citations)
      if (!articleOf(citation, doc) || !doc.path("number").equals(citation.path("documentNumber"))) return false;
    return true;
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
