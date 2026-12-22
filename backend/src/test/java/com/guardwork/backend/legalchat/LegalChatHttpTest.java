package com.guardwork.backend.legalchat;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.JsonNode;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

@SpringBootTest(properties = {"jobs.ai.enabled=true", "jobs.ai.worker-enabled=false",
    "jobs.ai.mode=crawler", "jobs.ai.legal-snapshot=test-labor-v1"})
class LegalChatHttpTest {
  static final AtomicReference<JsonNode> REQUEST = new AtomicReference<>();
  static final AtomicReference<String> RESPONSE = new AtomicReference<>();
  static final AtomicReference<Integer> STATUS = new AtomicReference<>(200);
  static final HttpServer ADAPTER = adapter();
  static final String PATH = "/api/candidates/me/legal-chat";
  @Autowired WebApplicationContext context;
  @Autowired ObjectMapper mapper;
  @Autowired JdbcTemplate database;
  MockMvc http;

  @DynamicPropertySource static void properties(DynamicPropertyRegistry registry) {
    registry.add("jobs.ai.adapter-url", () -> "http://127.0.0.1:" + ADAPTER.getAddress().getPort());
  }

  static HttpServer adapter() {
    try {
      var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
      server.createContext("/chat", exchange -> {
        var json = new ObjectMapper();
        JsonNode request = json.readTree(exchange.getRequestBody());
        REQUEST.set(request);
        String result = RESPONSE.get();
        if (result == null) {
          var report = json.createObjectNode();
          report.put("schemaVersion", "1");
          for (String field : new String[] {"mode", "profile", "legalSnapshot", "asOfDate"})
            report.set(field, request.path(field));
          report.put("model", "test-provider"); report.put("status", "ANSWERED");
          report.put("answer", "A grounded answer"); report.putArray("warnings").add("Verify applicability");
          report.putObject("usage").put("available", false);
          var citation = report.putArray("citations").addObject();
          citation.put("nodeId", "doc:139264:art:25"); citation.put("quote", "Source quotation");
          citation.put("label", "Điều 25"); citation.put("documentNumber", "45/2019/QH14");
          citation.put("effectiveStatus", ""); citation.put("quoteGrounded", true);
          citation.put("applicability", "UNVERIFIED"); result = json.writeValueAsString(report);
        }
        byte[] body = result.getBytes(java.nio.charset.StandardCharsets.UTF_8);
        exchange.sendResponseHeaders(STATUS.get(), body.length);
        exchange.getResponseBody().write(body); exchange.close();
      });
      server.start(); return server;
    } catch (java.io.IOException failure) { throw new ExceptionInInitializerError(failure); }
  }

  @BeforeEach void setup() {
    http = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
    RESPONSE.set(null); STATUS.set(200); REQUEST.set(null);
  }

  @Test void userReceivesGroundedAnswerAndProviderReceivesNoAccountData() throws Exception {
    String token = account();
    http.perform(post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
        .content("{\"question\":\"  Thử việc?  \"}"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.data.mode").value("crawler"))
        .andExpect(jsonPath("$.data.status").value("ANSWERED"))
        .andExpect(jsonPath("$.data.citations[0].quoteGrounded").value(true));
    assertThat(REQUEST.get().path("question").asText()).isEqualTo("Thử việc?");
    assertThat(REQUEST.get().size()).isEqualTo(5);
    assertThat(REQUEST.get().has("userId")).isFalse();
  }

  @Test void explicitDatesAreStrictAndMustMatchTheAdapterResponse() throws Exception {
    String token = account();
    for (String day : new String[]{"2013-04-30", "2013-05-01", "2020-12-31", "2021-01-01"}) {
      http.perform(post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
          .content(mapper.writeValueAsString(Map.of("question", "Test", "asOfDate", day))))
          .andExpect(status().isOk()).andExpect(jsonPath("$.data.asOfDate").value(day));
      assertThat(REQUEST.get().path("asOfDate").asText()).isEqualTo(day);
    }
    for (String day : new String[]{"2023-02-29", "20230101", "2023-1-1", "0000-01-01"})
      http.perform(post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
          .content(mapper.writeValueAsString(Map.of("question", "Test", "asOfDate", day))))
          .andExpect(status().isBadRequest());
  }

  @Test void fallbackReturnsHistoryOnlyForTheRequestedDay() throws Exception {
    var call = post(PATH).header("Authorization", account()).contentType(MediaType.APPLICATION_JSON)
        .content(mapper.writeValueAsString(Map.of("question", "Test", "asOfDate", "2023-06-01")));
    var original = http.perform(call).andExpect(status().isOk()).andReturn();
    var report = (com.fasterxml.jackson.databind.node.ObjectNode)
        mapper.readTree(original.getResponse().getContentAsByteArray()).path("data");
    report.put("status", "INSUFFICIENT_CONTEXT").putArray("citations");
    report.putObject("document").put("id", "doc:139264").put("title", "Bộ luật Lao động 2019")
        .put("number", "45/2019/QH14").put("validFrom", "2021-01-01").putNull("validTo")
        .putNull("effectiveStatus").put("applicability", "UNVERIFIED");
    var reference = report.putArray("historicalReferences").addObject().put("index", 0)
        .put("nodeId", "doc:10427:art:163").put("label", "Điều 163").put("quote", "Hội đồng")
        .put("purpose", "HISTORICAL_ONLY");
    var prior = reference.putObject("document").put("id", "doc:10427").put("number", "Không số")
        .put("title", "Bộ luật Lao động 1994").put("validFrom", "1995-01-01").put("validTo", "2013-05-01")
        .putNull("effectiveStatus").put("applicability", "UNVERIFIED");
    RESPONSE.set(report.toString());
    http.perform(call).andExpect(status().isOk()).andExpect(jsonPath("$.data.citations").isEmpty())
        .andExpect(jsonPath("$.data.historicalReferences[0].document.id").value("doc:10427"));
    RESPONSE.set(report.put("asOfDate", "2023-06-02").toString());
    http.perform(call).andExpect(status().isServiceUnavailable());
    report.put("asOfDate", "2023-06-01");
    prior.put("validTo", "2023-06-02");
    RESPONSE.set(report.toString());
    http.perform(call).andExpect(status().isServiceUnavailable());
  }

  @Test void datedCitationsMustCoverTheServerDayAndOnlyLinkToTheirDocument() throws Exception {
    String token = account();
    var call = post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
        .content("{\"question\":\"Test\"}");
    var original = http.perform(call).andExpect(status().isOk()).andReturn();
    var report = mapper.readTree(original.getResponse().getContentAsByteArray()).path("data");
    var citation = (com.fasterxml.jackson.databind.node.ObjectNode) report.at("/citations/0");
    String day = report.path("asOfDate").asText();
    citation.put("versionId", "doc:139264:art:25").put("versionValidFrom", day)
        .putNull("versionValidTo").put("availability", "AVAILABLE")
        .put("sourceUrl", "https://vbpl.vn/van-ban/chi-tiet/139264")
        .put("htmlId", "de39de50-315d-11f1-88bf-c3003d76fa60");
    RESPONSE.set(report.toString());
    var returned = http.perform(call).andExpect(status().isOk()).andReturn();
    assertThat(mapper.readTree(returned.getResponse().getContentAsByteArray()).at("/data/citations/0"))
        .isEqualTo(citation);
    for (String unsafe : new String[]{"https://vbpl.vn/van-ban/chi-tiet/123",
        "https://vbpl.vn@evil.example/van-ban/chi-tiet/139264", "javascript:alert(1)"}) {
      citation.put("sourceUrl", unsafe);
      RESPONSE.set(report.toString());
      http.perform(call).andExpect(status().isOk())
          .andExpect(jsonPath("$.data.citations[0].sourceUrl").doesNotExist())
          .andExpect(jsonPath("$.data.citations[0].htmlId").doesNotExist());
    }
    citation.put("sourceUrl", "https://vbpl.vn/van-ban/chi-tiet/139264").put("htmlId", "unsafe");
    RESPONSE.set(report.toString());
    http.perform(call).andExpect(status().isOk())
        .andExpect(jsonPath("$.data.citations[0].htmlId").doesNotExist());
    for (var entry : Map.of("versionValidTo", day, "versionValidFrom", "2026-02-30",
        "versionId", "doc:139264:art:17", "availability", "UNKNOWN").entrySet()) {
      var previous = citation.get(entry.getKey());
      citation.put(entry.getKey(), entry.getValue());
      RESPONSE.set(report.toString());
      http.perform(call).andExpect(status().isServiceUnavailable());
      citation.set(entry.getKey(), previous);
    }
    citation.put("availability", "REPEALED").put("applicability", "VERIFIED");
    RESPONSE.set(report.toString());
    http.perform(call).andExpect(status().isServiceUnavailable());
    citation.put("availability", "AVAILABLE").put("applicability", "UNVERIFIED")
        .putNull("versionValidFrom").put("versionValidTo", "2099-01-01");
    RESPONSE.set(report.toString());
    http.perform(call).andExpect(status().isServiceUnavailable());
  }

  @Test void anonymousStaffAndDeactivatedAccountsCannotSpendProviderCalls() throws Exception {
    http.perform(post(PATH).contentType(MediaType.APPLICATION_JSON).content("{\"question\":\"Test\"}"))
        .andExpect(status().isUnauthorized());
    String token = account();
    database.update("UPDATE users SET self_service_state='DEACTIVATED' WHERE username=?", username);
    http.perform(post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
        .content("{\"question\":\"Test\"}")).andExpect(status().isUnauthorized());
    token = account();
    database.update("UPDATE users SET role='STAFF' WHERE username=?", username);
    String response = http.perform(post("/api/auth/login").header("X-Guardian-Portal", "staff")
        .contentType(MediaType.APPLICATION_JSON).content(mapper.writeValueAsString(Map.of(
            "usernameOrEmail", username, "password", "Password123"))))
        .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    String staff = "Bearer " + mapper.readTree(response).path("data").path("accessToken").asText();
    http.perform(post(PATH).header("Authorization", staff).contentType(MediaType.APPLICATION_JSON)
        .content("{\"question\":\"Test\"}")).andExpect(status().isForbidden());
    assertThat(REQUEST.get()).isNull();
  }

  @Test void emptyOversizedAndNonTextQuestionsFailBeforeTheAdapter() throws Exception {
    String token = account();
    for (String body : new String[] {"[]", "{", "{}", "{\"question\":23}", "{\"question\":\"  \"}",
        mapper.writeValueAsString(Map.of("question", "x".repeat(2001)))}) {
      http.perform(post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
          .content(body)).andExpect(status().isBadRequest());
    }
    assertThat(REQUEST.get()).isNull();
  }

  @Test void malformedOrWrongModeOutputIsAnErrorNeverASampleAnswer() throws Exception {
    String token = account();
    for (String result : new String[] {"not JSON", "{\"mode\":\"stub\",\"answer\":\"Sample\"}"}) {
      RESPONSE.set(result);
      http.perform(post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
          .content("{\"question\":\"Test\"}")).andExpect(status().isServiceUnavailable());
    }
    STATUS.set(429);
    http.perform(post(PATH).header("Authorization", token).contentType(MediaType.APPLICATION_JSON)
        .content("{\"question\":\"Test\"}")).andExpect(status().isTooManyRequests());
  }

  String username;
  String account() throws Exception {
    username = "chat_" + UUID.randomUUID().toString().replace("-", "");
    http.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
        .content(mapper.writeValueAsString(Map.of("firstName", "Ánh", "lastName", "Nguyễn", "username", username,
            "email", username + "@example.vn", "password", "Password123")))).andExpect(status().isCreated());
    String response = http.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
        .content(mapper.writeValueAsString(Map.of("usernameOrEmail", username, "password", "Password123"))))
        .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    return "Bearer " + mapper.readTree(response).path("data").path("accessToken").asText();
  }
}
