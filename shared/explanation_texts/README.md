# Explanation texts

`en.json` lists every text PulseService explains events and crashes with: its ID, the English text and the names of its values.

```json
"service_crash.summary": {"text": "The {service} service stopped unexpectedly.", "values": ["service"]}
```

The service sends the English text and, next to it, the IDs and values it was made from (`ExplanationText` in [`pulse.proto`](../pulse_protocol/proto/pulse.proto)). A translation is found by the ID.

The file is generated. Do not edit it by hand: the texts are in `service/pulse_service/src/intelligence/`, those of the event rules in `event_intelligence.cpp` and all others in `explanation_texts.hpp`.

## Changing a text

1. A text that says something else gets a new ID. For a rule that is a new `text_key`. An old translation then never sits on a new statement. Correcting a typo keeps the ID.
2. Keep sentences whole. A value is a name, a path or a code, never a piece of a sentence.
3. Build the service tests and update the file:

   ```powershell
   build/service/Release/explanation_texts_tests.exe shared/explanation_texts/en.json --write
   ```

`explanation_texts_tests` fails in CI when the file does not match the service.
