# Current hosted-editor checks

The current Lua/ZX player replaces the historical Arcade/Inbe assembly and
print-only probes in this directory.

- `make public-editor-test` exercises public authoring, drafts, collections,
  Unicode fields, clipboard and sharing through the current editor.
- `make inbe-ui-test` exercises the production Classic/editor guest images in
  the VM and in a source-free native host, including viewport isolation,
  profile access, gameplay, account drafts, save failure recovery, keyboard
  cleanup and returning to the host. The CLI uses isolated signed-out and valid
  signed-in offline accounts.
- `make editor-ui-test` exercises the private developer editor.

Graphical checks use private Xvfb displays with inherited desktop/session
variables scrubbed. Their disposable profiles live outside the checkout.
