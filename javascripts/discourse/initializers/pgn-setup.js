import { later } from "@ember/runloop";
import { withPluginApi } from "discourse/lib/plugin-api";
import I18n from "I18n";
import loadScript from "discourse/lib/load-script";

// The PgnViewer bundle is a theme asset (assets/pgnviewer.js, see about.json):
// Discourse refuses theme JavaScript files over 1 MiB, and the bundle is bigger.
// It is loaded once, on the first post that has a board, and defines window.PGNV.
let pgnvLoading;
function loadPgnViewer() {
  if (window.PGNV) return Promise.resolve();
  if (!pgnvLoading) {
    const url = settings.theme_uploads_local?.pgnviewer || settings.theme_uploads?.pgnviewer;
    if (!url) return Promise.reject(new Error("PgnViewer asset 'pgnviewer' not found in the theme"));
    pgnvLoading = loadScript(url).catch((e) => {
      pgnvLoading = null;
      throw e;
    });
  }
  return pgnvLoading;
}

function dashToCamel(str) {
  if (!str) return "";
  return str.split('-').map((part, index) => {
    if (index === 0) return part;
    return part.charAt(0).toUpperCase() + part.slice(1);
  }).join('');
}

// Layouts known to PgnViewer (see Layout in pgn-viewer src/types.ts).
// "lichess" needs a PgnViewer build that includes it (see prepare-pgnviewer.sh).
const LAYOUTS = ["top", "bottom", "left", "right", "lichess"];

function chooseLayout(blockLayout) {
  const layout = (blockLayout || settings.layout || "").toLowerCase();
  return LAYOUTS.includes(layout) ? layout : undefined;
}

// Block `mode` -> PgnViewer function. No mode means "view" (or "board" for a bare FEN).
const MODES = {
  view: "pgnView",
  board: "pgnBoard",
  print: "pgnPrint",
  puzzle: "pgnPuzzle",
  training: "pgnTraining",
};

function chooseMode(blockMode, isFen) {
  const mode = (blockMode || "").toLowerCase();
  if (MODES[mode]) return mode;
  if (mode) {
    // eslint-disable-next-line no-console
    console.warn(`discourse-pgn: unknown mode "${blockMode}", using the default`);
  }
  return isFen ? "board" : "view";
}

// A bare FEN: the 8 ranks, then optionally the other fields, on a single line.
// A PGN with a [FEN "..."] header (puzzles!) is not a FEN.
// Sizes: a number means pixels ("300" -> "300px"). PgnViewer computes its grid in
// pixels, so board-size, moves-width, moves-height and width should be px.
function cssSize(value) {
  const v = (value || "").toString().trim();
  if (/^\d+(\.\d+)?$/.test(v)) return `${v}px`;
  if (/^\d+(\.\d+)?(px|em|rem|%|vw)$/.test(v)) return v;
  return undefined;
}

// CSS custom properties a theme can define in its SCSS, on an ancestor of the
// boards (e.g. :root, .cooked or div.pgn):
//   --pgn-board-size, --pgn-moves-width, --pgn-moves-height, --pgn-width, --pgn-moves-gap
function themeSizes(elem) {
  const style = getComputedStyle(elem);
  const read = (name) => cssSize(style.getPropertyValue(name));
  return {
    boardSize: read("--pgn-board-size"),
    movesWidth: read("--pgn-moves-width"),
    movesHeight: read("--pgn-moves-height"),
    width: read("--pgn-width"),
    gap: read("--pgn-moves-gap"),
  };
}

function isFenString(str) {
  const fenRegex = /^[pnbrqkPNBRQK1-8]+(\/[pnbrqkPNBRQK1-8]+){7}(\s+\S+)*$/;
  return fenRegex.test((str || "").trim());
}

function parseConfig(configString) {
  if (typeof configString === 'undefined' || !configString) return {};
  let config = {};
  configString.split(';').forEach((entry) => {
    try {
      const [key, value] = entry.split(':');
      if (key && value) {
        config[dashToCamel(key.trim())] = value.trim();
      }
    } catch (error) {
      console.log("Ignoring malformed entry: ", entry);
    }
  });
  return config;
}

// Questa funzione ora si concentra sulla preparazione dei dati e sulla sostituzione del nodo
function prepareAndReplace(element, dataId) {
  const pgnBlocks = element.querySelectorAll("pre[data-code-wrap=pgn]");
  let count = 0;

  pgnBlocks.forEach((pre) => {
    const pgnData = pre.querySelector("code")?.textContent || "";
    const configData = pre.dataset.codeConfig || "";
    const id = `board-${dataId}-${count++}`;

    const pgnDiv = document.createElement("div");
    pgnDiv.id = id;
    pgnDiv.className = "pgn";
    pgnDiv.textContent = pgnData;
    pgnDiv.dataset.config = configData;

    // Sostituisce l'intero blocco <pre> con il nostro <div>
    pre.replaceWith(pgnDiv);
  });
}

function renderPgn(elem) {
  // Cattura il contenuto prima di schedulare, per sicurezza contro mutazioni DOM
  const content = elem.textContent;
  const configData = elem.dataset.config;

  elem.dataset.rendered = "true";

  loadPgnViewer().then(() => later(() => {
    // Verifica che l'elemento sia ancora nel DOM
    if (!document.getElementById(elem.id)) return;

    const config = parseConfig(configData);
    const isFen = isFenString(content);
    const mode = chooseMode(config.mode, isFen);
    const boardOnly = mode === "board";
    let args = {};

    if (isFen) {
      args.position = content;
    } else {
      args.pgn = content;
    }

    args.pieceStyle = config.pieceStyle || settings.piece_style;
    args.theme = config.theme || settings.theme;
    args.locale = config.locale || settings.locale;
    if (!boardOnly) {
      const layout = chooseLayout(config.layout);
      if (layout) {
        args.layout = layout;
      }
    }
    // Sizes: block config first, then the CSS variables of the theme, then the
    // component settings.
    const fromTheme = themeSizes(elem);
    const boardSize = cssSize(config.boardSize) || fromTheme.boardSize || cssSize(settings.board_size);
    const movesWidth = cssSize(config.movesWidth) || fromTheme.movesWidth || cssSize(settings.moves_width);
    const movesHeight = cssSize(config.movesHeight) || fromTheme.movesHeight;
    const width = cssSize(config.width) || fromTheme.width;
    if (boardSize) args.boardSize = boardSize;
    if (movesWidth && !boardOnly) args.movesWidth = movesWidth;
    if (movesHeight && !boardOnly) args.movesHeight = movesHeight;
    if (width) args.width = width;
    // Space between board and moves, used by common/common.scss
    const gap = cssSize(config.gap) || fromTheme.gap || cssSize(settings.moves_gap);
    if (gap) {
      elem.style.setProperty("--pgn-moves-gap", gap);
    }

    // Names of the players (headers of the PGN), not for a bare board
    if (!boardOnly) {
      args.headers = typeof config.headers !== "undefined" ? config.headers !== "false" : settings.show_players;
    }
    // Comments panel of the lichess layout: never shrinks while moving
    const commentBox = (config.commentBox || settings.comment_box || "").toLowerCase();
    if (["fixed", "expandable", "toggle"].includes(commentBox)) {
      args.commentBox = commentBox;
    }
    const commentBoxLines = parseInt(config.commentBoxLines || settings.comment_box_lines, 10);
    if (commentBoxLines > 0) {
      args.commentBoxLines = commentBoxLines;
    }

    if (typeof config.orientation !== 'undefined') {
      args.orientation = config.orientation;
    }
    args.coordsInner = (typeof config.innerCoords !== 'undefined') ? true : settings.inner_coords;
    if (settings.marker) {
      args.colorMarker = "circle";
    }

    PGNV[MODES[mode]](elem.id, args);
  })).catch((e) => {
    // eslint-disable-next-line no-console
    console.error("discourse-pgn: cannot load PgnViewer", e);
  });
}

function initialize(api) {
  api.decorateCookedElement((element, decoratorHelper) => {
    if (!decoratorHelper) return;

    const post = decoratorHelper.getModel();
    const dataId = post?.id;
    if (!dataId) return;

    // 1. Trasforma i blocchi <pre> in <div class="pgn">
    prepareAndReplace(element, dataId);

    // 2. Renderizza solo i div non ancora processati
    const nodes = element.querySelectorAll('div.pgn:not([data-rendered])');
    nodes.forEach(renderPgn);
  }, { id: "discourse-pgn-component", onlyStream: true });
}

export default {
  name: "discourse-pgn",
  initialize() {
    // Usiamo una versione API più recente per sicurezza
    withPluginApi("1.0.0", initialize);
  },
};