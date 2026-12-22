package com.guardwork.backend.common.utils;

import java.time.*;
import java.time.format.DateTimeParseException;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

public final class AnalysisDate {
  private AnalysisDate() {}

  public static LocalDate vietnamDay(Instant instant) {
    return LocalDate.ofInstant(instant, ZoneId.of("Asia/Ho_Chi_Minh"));
  }

  public static LocalDate resolve(Object value, Instant now) {
    if (value == null) return vietnamDay(now);
    if (value instanceof String day && day.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}") && !day.startsWith("0000")) {
      try {
        return LocalDate.parse(day);
      } catch (DateTimeParseException invalid) {
        // Use the same response for malformed dates and impossible calendar days.
      }
    }
    throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "40024 INVALID_AS_OF_DATE");
  }
}
