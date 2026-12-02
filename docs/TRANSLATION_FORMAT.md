# Translation JSON format

Use UTF-8 JSON, with a maximum file size of 64 MB. This is the same schema used by the bundled KJV and BSB files. Import through **Settings > Import Translation…**.

## Example

This is original sample text, not a Bible translation:

```json
{
  "schemaVersion": 1,
  "translation": "EXAMPLE",
  "name": "Original Example Text",
  "language": "en",
  "books": [
    {
      "id": "GEN",
      "name": "Genesis",
      "chapters": [
        {
          "chapter": 1,
          "verses": [
            { "verse": 1, "text": "The first original sample sentence." },
            { "verse": 2, "text": "The second original sample sentence." },
            {
              "verse": 3,
              "text": "The third original sample sentence.",
              "headings": ["An optional heading"]
            }
          ]
        }
      ]
    }
  ]
}
```

## Required fields

- `schemaVersion`: the integer `1`.
- `translation`: a unique identifier of 1 to 24 uppercase ASCII letters, digits, underscores, or hyphens. It must start with a letter. It becomes the saved filename and the popup abbreviation. Bundled or previously installed identifiers cannot be overwritten.
- `name`: a nonempty display name.
- `language`: a nonempty language tag, such as `en`.
- `books`: a nonempty array. Each book requires `id`, `name`, and `chapters`.
- Book `id`: a unique ID from [Resources/BibleBooks.json](../Resources/BibleBooks.json), such as `GEN`, `PSA`, `JHN`, `1CO`, or `REV`. The current catalog covers 66 books.
- Book `name`: a nonempty name. Popup reference names use the app's canonical book catalog.
- `chapters`: a nonempty array. Each chapter requires `chapter` and `verses`.
- `chapter`: an integer from 1 to 999, unique within the book and in increasing order.
- `verses`: a nonempty array. Each verse requires `verse` and `text`.
- `verse`: an integer from 1 to 999, unique within the chapter and in increasing order.
- `text`: a nonempty plain-text string. HTML is not rendered.

Partial translations and gaps in numbering are allowed. Do not renumber omitted verses. Numbers describe the supplied text and are not checked against one particular translation's chapter lengths. Duplicate JSON object keys are not supported; use each field once.

Optional verse `headings` must be an array of strings. Headings are accepted but not displayed in Scripture popups. Psalm titles embedded in `text` are displayed as supplied. Additional metadata such as top-level `metadata` and book `testament` is accepted but is not used for passage display.

## Validation and storage

Malformed JSON, missing fields, incorrect types, unsupported schema versions, unknown book IDs, unsafe identifiers, empty required values, and invalid or duplicate numbering are rejected. An error names the affected field or JSON path. The app validates the whole document before writing its managed copy. The original selected file is left unchanged.

After import, the translation appears in Settings and Scripture popups, becomes the default selection, and contributes its verse numbers to reference detection in open books. It is available again after relaunch. Missing verses can offer alternatives among the translations actually installed.

Imported files are stored in the app sandbox's Application Support directory under `Translations/`, not in the Git checkout. Imports are local to each Mac. Import the file separately on another Mac if you have the right to use it there. The app does not obtain translations from the internet and does not sync their text.

You are responsible for having the right to use every translation you import. Import support does not grant redistribution rights.
