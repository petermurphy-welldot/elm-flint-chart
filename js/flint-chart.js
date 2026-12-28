import { mountChart } from "flint-chart/interactive";

const RESIZE_DELAY_MS = 150;
const RESIZE_TOLERANCE_PX = 4;

/**
 * <flint-chart> draws the chart that Elm's `Flint.view` describes.
 *
 * Elm sets one property, `chart`: `{ spec, fitWidth }`. Every render
 * sets a new object, so an equal one is ignored.
 *
 * Events, all of them caused by the reader or by Flint, never by Elm setting
 * the property:
 *
 * - `flint-select`    detail: the indexes of the selected rows in the chart's data
 * - `flint-warnings`  detail: Flint's warnings, sent only when there are some
 * - `flint-error`     detail: the message of a chart that could not be drawn
 */
export class FlintChartElement extends HTMLElement {
  #chart = null;
  // What is on screen: { kind: "drawn", chart, surface, stage, width }
  // or { kind: "failed", stage }, whose stage holds the message.
  #current = null;
  #pending = null; // the "drawn" chart being mounted, hidden until it is ready
  #scheduled = false;
  #resizeObserver = null;
  #resizeTimer = undefined;

  constructor() {
    super();
    // The shadow root only holds the display style. The chart itself is slotted
    // from the light DOM, because Flint adds its styles to the document.
    const root = this.attachShadow({ mode: "open" });
    const style = document.createElement("style");
    style.textContent =
      ":host { display: block; position: relative; min-width: 0 } :host([hidden]) { display: none }";
    root.append(style, document.createElement("slot"));
  }

  get chart() {
    return this.#chart;
  }

  set chart(next) {
    if (deepEqual(this.#chart, next)) return;
    this.#chart = next;
    this.#schedule();
  }

  connectedCallback() {
    // Elm may have set the property before this class was defined.
    if (Object.hasOwn(this, "chart")) {
      const value = this.chart;
      delete this.chart;
      this.chart = value;
    }
    if (!this.#current && !this.#pending) this.#schedule();
  }

  disconnectedCallback() {
    // Moving a node disconnects and reconnects it in the same task; keep the chart then.
    queueMicrotask(() => {
      if (!this.isConnected) this.#teardown();
    });
  }

  #schedule() {
    if (this.#scheduled) return;
    this.#scheduled = true;
    queueMicrotask(() => {
      this.#scheduled = false;
      if (this.isConnected && this.#chart) this.#mount();
    });
  }

  #mount() {
    this.#discard(this.#pending);
    this.#pending = null;

    const { spec, fitWidth } = this.#chart;
    const width = fitWidth ? Math.floor(this.clientWidth) : undefined;
    this.#observeSize(fitWidth);
    // Nothing to lay out into yet: the resize observer mounts the chart once there is.
    if (fitWidth && width === 0) return;

    const stage = document.createElement("div");
    if (this.#current) {
      stage.style.cssText =
        "position:absolute;top:0;left:0;visibility:hidden;pointer-events:none";
    }
    this.append(stage);

    let surface;
    try {
      surface = mountChart(stage, spec, {
        backend: "vegalite",
        availableSize: fitWidth ? { width } : undefined,
      });
    } catch (error) {
      stage.remove();
      this.#showError(error);
      return;
    }

    const mounted = {
      kind: "drawn",
      chart: this.#chart,
      surface,
      stage,
      width,
    };
    this.#pending = mounted;
    surface.onChange((change) => {
      if (
        change.source !== "reader" ||
        change.phase !== "commit" ||
        !change.changed.includes("selected") ||
        // A newer chart is on its way, whose rows these indexes don't belong to.
        mounted.chart !== this.#chart
      )
        return;
      this.#emit("flint-select", selectedRows(change.state.selected));
    });
    surface.ready.then(
      () => {
        if (this.#pending !== mounted) return;
        this.#discard(this.#current);
        stage.removeAttribute("style");
        this.#current = mounted;
        this.#pending = null;
        surface.warnings.then((warnings) => {
          if (warnings.length > 0 && this.#current === mounted)
            this.#emit("flint-warnings", warnings);
        });
        if (fitWidth) {
          this.#fit(mounted);
          this.#resize();
        }
      },
      (error) => {
        if (this.#pending !== mounted) return;
        this.#pending = null;
        this.#discard(mounted);
        this.#showError(error);
      },
    );
  }

  #showError(error) {
    this.#discard(this.#current);

    const message = error instanceof Error ? error.message : String(error);
    const stage = document.createElement("div");
    stage.setAttribute("role", "alert");
    stage.textContent = `Chart could not be drawn: ${message}`;
    this.append(stage);
    this.#current = { kind: "failed", stage };
    console.error("[elm-flint-chart]", error);
    this.#emit("flint-error", message);
  }

  #observeSize(fitWidth) {
    if (!fitWidth) {
      this.#resizeObserver?.disconnect();
      this.#resizeObserver = null;
      clearTimeout(this.#resizeTimer);
      return;
    }
    if (this.#resizeObserver) return;
    this.#resizeObserver = new ResizeObserver(() => {
      clearTimeout(this.#resizeTimer);
      this.#resizeTimer = setTimeout(() => this.#resize(), RESIZE_DELAY_MS);
    });
    this.#resizeObserver.observe(this);
  }

  /** Lays the chart out for a new width, in place where Flint can, so a selection survives. */
  async #resize() {
    const width = Math.floor(this.clientWidth);
    if (width === 0 || this.#pending || !this.isConnected) return;
    const mounted = this.#current;
    if (!mounted) {
      this.#schedule();
      return;
    }
    if (
      mounted.kind !== "drawn" ||
      Math.abs(width - mounted.width) < RESIZE_TOLERANCE_PX
    )
      return;
    mounted.width = width;
    const inPlace = await mounted.surface.relayout({ width });
    if (this.#current !== mounted) return;
    if (inPlace) this.#fit(mounted);
    else this.#schedule();
  }

  /** Scales down what Flint couldn't lay out narrow enough, as its React component does. */
  #fit({ surface, stage }) {
    stage.style.cssText = "width:max-content";
    const { offsetWidth, offsetHeight } = stage;
    const scale = Math.min(1, this.clientWidth / offsetWidth);
    if (scale < 1) {
      // A transform keeps the space of the full size, so the margins give it back.
      stage.style.transformOrigin = "0 0";
      stage.style.transform = `scale(${scale})`;
      stage.style.marginRight = `${offsetWidth * (scale - 1)}px`;
      stage.style.marginBottom = `${offsetHeight * (scale - 1)}px`;
    }
    surface.refresh();
  }

  #emit(name, detail) {
    this.dispatchEvent(new CustomEvent(name, { detail }));
  }

  #discard(mounted) {
    if (!mounted) return;
    if (mounted.kind === "drawn") mounted.surface.destroy();
    mounted.stage.remove();
  }

  #teardown() {
    this.#observeSize(false);
    this.#discard(this.#pending);
    this.#discard(this.#current);
    this.#pending = null;
    this.#current = null;
  }
}

/**
 * The rows behind the selected marks. `Flint` numbers its rows in `__row`, which
 * Flint keeps on each mark it draws from one row; a mark it computes from
 * several (a histogram's bar) has none.
 */
function selectedRows(elements) {
  const rows = elements
    .map((element) => element.value.__row)
    .filter((row) => Number.isInteger(row));
  return [...new Set(rows)].sort((a, b) => a - b);
}

/** Structural equality of JSON values. */
function deepEqual(a, b) {
  if (a === b) return true;
  if (
    typeof a !== "object" ||
    typeof b !== "object" ||
    a === null ||
    b === null ||
    Array.isArray(a) !== Array.isArray(b)
  )
    return false;
  const keys = Object.keys(a);
  return (
    keys.length === Object.keys(b).length &&
    keys.every((key) => Object.hasOwn(b, key) && deepEqual(a[key], b[key]))
  );
}

/** Registers `<flint-chart>`. Call it once, before `Elm.Main.init`. */
export function defineFlintChart() {
  if (!customElements.get("flint-chart")) {
    customElements.define("flint-chart", FlintChartElement);
  }
}
