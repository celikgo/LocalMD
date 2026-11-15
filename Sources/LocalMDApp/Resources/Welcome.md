# A quiet place for your docs.

Your repository. Your files. Your machine.

LocalMD is a fast, read-only Markdown workspace for the documentation you use while building software. Open a README, drop in a few files, or browse an entire project.

> [!TIP]
> Press **⌘O** to open files, **⇧⌘O** to open a folder, and **⌘F** to find something in the current document.

## Built for the way you work

| Feature | Ready when you are |
| :-- | :-- |
| GitHub-flavored Markdown | Tables, task lists, and strikethrough |
| Code blocks | Syntax highlighting, without an internet connection |
| Technical diagrams | Mermaid flowcharts and sequence diagrams |
| Math & footnotes | KaTeX formulas and linked references |
| Project navigation | Folder tree, document tabs, and heading outline |

## Read the implementation

```typescript
type Document = {
  path: string;
  content: string;
  readonly: true;
};

async function openDocument(path: string): Promise<Document> {
  const content = await readLocalFile(path);
  return { path, content, readonly: true };
}
```

Switch to **Source** to see the original Markdown, or choose **Split** to keep both in view. Nothing you read changes the source file.

## Keep the whole picture

```mermaid
flowchart LR
    A[Local files] --> B[Read-only workspace]
    B --> C[Markdown preview]
    B --> D[Source view]
    C --> E[Find & navigate]
```

### Small details, less friction

- [x] Follow links between local Markdown files
- [x] Find text with case and whole-word options
- [x] See external changes without reopening the file
- [x] Read in light or dark mode
- [x] Keep document content out of app storage

## Local by design

No account, no telemetry, no background network requests. The renderer and its fonts ship inside the app. Remote images are blocked; external links open only after your confirmation.

File content and the list of opened files live in memory for the current session. Close a tab to release its content. LocalMD never writes back to your documents.[^privacy]

[^privacy]: LocalMD is a viewer, not an encrypted vault. Your operating system and filesystem retain their normal responsibilities.

## Make yourself at home

Use **⌘+** and **⌘−** to adjust the text size. Press **⌘G** and **⇧⌘G** to move through search results. Toggle the outline to jump straight to the section you need.

Open a project folder to get started.
