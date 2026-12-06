# ADR 0010: Preview compatibility for empty nested list items

- Status: accepted
- Date: 2026-12-06
- Related spec story: 73

## Context

The `markdown` 7.3.1 parser drops the visible text of a parent list item when
it is followed by an empty indented child marker:

```markdown
- Parent text
  -
```

The AST contains a parent `<li>` with only a nested `<ul>`; `Parent text` is
absent before `markdown_widget` renders any widgets. The same source renders
correctly when the child contains text.

## Decision

Prepare only the Preview render input with
`prepareMarkdownForPreview`. The helper inserts an invisible zero-width space
(U+200B) after an empty unordered list marker. This makes the marker non-empty
to the parser, preserves the parent text, and leaves the child visually empty.

The transform:

- never changes the editor buffer, autosave payload, or file on disk;
- leaves ordered markers and task-list markers unchanged;
- leaves fenced code blocks unchanged;
- leaves inline code spans unchanged.

## Consequences

Preview can render the parent text even when the child list item is empty.
The compatibility transform is isolated in
`lib/logic/markdown_preview_input.dart`, so it can be removed when the upstream
Markdown parser is fixed. Because it operates on a derived render string,
there is no data migration and no persisted-format change.
