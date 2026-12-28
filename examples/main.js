import { defineFlintChart } from "../js/flint-chart.js";
import { Elm } from "./src/Main.elm";

defineFlintChart();

Elm.Main.init({ node: document.getElementById("app") });
