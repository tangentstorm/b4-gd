# Cart picker and Save .b4

The cart row is in the left column, between the title row and the canvas: `Cart: [giraffe v] [Save .b4]`.
Play mode (F / F11) hides it.

## Cart picker

- The list is the `*.b4` files in `res://carts` that have a `__gfx__` section line, also an empty one (`B4Cart.list_names(dir, true)`, `B4Cart.has_gfx`): `giraffe`, `hello` and `ld28`. The terminal carts (`hello-term`, `mineswpr-*`) have only `__code__` and belong to other scenes, so they are not in the list.
- A pick loads the `__code__` of that cart into the code editor, replaces the live sprites / map / palette
  with those of the cart (`B4Cart.replace_assets`: nothing of the previous cart stays), and runs the cart.
- The cart that you leave is kept in memory if it has edits (code buffer + live assets). When you pick it
  again you get those edits. The status line then says `loaded hello (edits of this session)`.
  A cart with no edits loads from its file.
- The session copy is memory only. A page reload or an app restart gives the packed carts again.
- The user arg `cart=name` sets the first cart.

## Save .b4

Save makes one `.b4` text file from the code buffer and the live gfx / map / palette (`B4Cart.serialize`).
The pencil editors and the code buffer stay authoritative in memory. Only Save makes a file.

| Platform | What Save does |
|----------|----------------|
| Web | The browser downloads `<cart>.b4` (`JavaScriptBridge.download_buffer`). The page has no disk cart: the packed cart does not change, and a reload does not show the download. |
| Native | A file dialog, then a write to the path that you select (`Main.save_cart_to`). `.b4` is added if the name has no extension. Save checks the write and reads the file back: a cut or empty file is a `save error`, not `saved`. |

The status line shows the result: `download giraffe.b4 (N bytes) ...`, `saved <path> (N bytes)` or `save error: ...`.

To use a saved cart: put the file in `carts/` of the project and export again. There is no upload control.

## Test

```
godot --headless --path . --import
godot --headless --path . --script res://tools/test_cart_save.gd
godot --headless --path . --script res://tools/test_ld28.gd
```

Headless, no network. Files go only to a new directory below the system temp directory.
The web download call is not in the test: it needs a browser.
