## discourse-pgn theme component

Adds an interactive chessboard that can displays PGN files.

It's based on [PgnViewer](https://github.com/mliebelt/pgn-viewer), a JavaScript component that can display PGNs on webpages.

### Installation

This is a theme component, so you just need to upload it in the administration page of your Discourse and activate it on your theme.

At the moment, due to a limitation of the JS component, you must add `'unsafe-eval'` (note the apexes) on "content_security_policy_script_src" setting from your Administration settings page. It has not yet been fixed, and if you are confortable with this security setting, please do not use this component.

### Usage

This component can be used on post by adding a code block with the `pgn` language setting. A single configuration string can be added to modify the appearance and behaviour of the component.

For example:

    ```pgn config=theme:green;piece-style=maya
    1. e4 e5 2. Nf3 Nc6
    ```

### Settings

In the component settings you can choose the defaults for every board: `layout` (top, bottom, left, right, lichess), `board_size`, `moves_width`, `moves_gap`, `theme`, `piece_style`, `locale`, `marker` and `inner_coords`. Each one can be overridden per block, see below.

### Sizes from the theme

A theme can set the sizes in its SCSS with CSS variables, on `:root`, `.cooked` or `div.pgn`:

    :root {
      --pgn-board-size: 400px;
      --pgn-moves-width: 320px;
      --pgn-moves-gap: 24px;
      /* also --pgn-moves-height and --pgn-width */
    }

They win over the component settings, and the block config wins over them. Board size, moves width and height and width are read once, when the board is drawn: use pixels (or a bare number), as PgnViewer computes its grid in pixels.

### Updating PgnViewer

The PgnViewer bundle lives in `assets/pgnviewer.js` and is loaded as a theme asset (Discourse does not accept theme JavaScript files over 1 MiB, and the bundle is bigger). `prepare-pgnviewer.sh` rebuilds it and applies the patches Discourse needs (ES module and CSP compatibility):

    # from a git repository, optionally a branch, tag or commit
    ./prepare-pgnviewer.sh --git https://github.com/mliebelt/pgn-viewer.git --ref main

    # from a local checkout (uncommitted changes included; the folder is copied, not touched)
    ./prepare-pgnviewer.sh --path ../pgn-viewer
    ./prepare-pgnviewer.sh --path ../pgn-viewer --in-place   # build inside it, reusing node_modules

    # a published release from npm
    ./prepare-pgnviewer.sh --npm 1.8.3

Building needs git, node and npm with access to the npm registry. The first line of `assets/pgnviewer.js` records where the bundle was built from. Then run `./pack.sh` to make the zip to upload.

The `lichess` layout is not in a published PgnViewer release yet: build from a checkout that has it.

### Block parameters

The component can be configured on a per-block bases. A single parameter `config` can be specified in the pgn code block, with a strict format.

The config string is a set of key/value pairs separated by ";". Key and Values are separated by ":".

The following keys are recognized:

- `theme`: the theme for chessboard to use. It can be one on the following list: green, zeit, informator, sportverlag, beyer, falken, blue

- `piece-style`: The style for the pieces. It can be one between: merida, case, wikipedia, alpha, uscf, condal, maya, leipzig

- `locale`: the locale for the moves, translated by the component.

- `mode`: how the game is shown. One of:
  - `view` (default): the game with the moves, to play through it;
  - `board`: only the board, at the given position (the default for a bare FEN);
  - `print`: a printable version, with the moves and the diagrams, without buttons;
  - `puzzle`: the reader has to find the moves of the game. Put the starting position in the `FEN` header of the PGN.
  - `training`: like `puzzle`, but a wrong move is not corrected. The reader plays all the moves of the line (both sides); only after the last one it is shown whether the line is right or wrong, without saying which move was wrong. The comments of the PGN are shown only with the solution. When the line is completed, the board becomes a normal viewer (like `view`) of the whole game, with variations and comments. Buttons: start again, take back, show the solution.

  For example `config=mode:puzzle`.

- `layout`: where the moves are placed around the board. One of: top, bottom, left, right, lichess. The default comes from the `layout` setting of the component. `lichess` puts the moves as a grid at the right of the board, big navigation buttons below it and the comments in a panel at the bottom. Ignored for FEN positions (board only).

- `board-size`: size of the board, e.g. `400px` (a bare number means pixels). Default from the `board_size` setting.

- `moves-width`: width of the moves table in the left, right and lichess layouts, e.g. `300px`. Default from the `moves_width` setting.

- `moves-height`: height of the moves in the top and bottom layouts, e.g. `200px`.

- `width`: total width of the viewer (board plus moves), e.g. `640px`.

- `gap`: space between the board and the moves table in the left, right and lichess layouts, e.g. `24px` or `1.5em`. Default from the `moves_gap` setting.

  For example `config=layout:lichess;board-size:400;moves-width:320;gap:24px`.

- `headers`: `true` or `false`, show the names of the players (the `White` and `Black` headers of the PGN) above and below the board. Default from the `show_players` setting.

- `comment-box`: the comments panel of the lichess layout, which never shrinks or disappears while moving through the game (the page would jump). One of:
  - `expandable` (default): grows with the comments, up to `comment-box-lines` lines (then it scrolls), never shrinks;
  - `fixed`: always `comment-box-lines` lines high;
  - `toggle`: the reader shows or hides the comments with a click on its title.

  Default from the `comment_box` setting. A game without any comment has no panel.

- `comment-box-lines`: lines of the comments panel, see `comment-box`. Default from the `comment_box_lines` setting (4).

  For example `config=layout:lichess;comment-box:fixed;comment-box-lines:3`.

- `orientation`: to rotate the board and set the black pieces on the bottom, set it to `black`, or `white` to have non rotated board.

See the PgnViewer site for further information.

