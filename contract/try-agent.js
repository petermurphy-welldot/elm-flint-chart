// Asks a real model for charts of made-up data, to see how well it does with the
// schema and the problems Flint.Agent writes. It makes paid calls, so run it by hand:
//
//   ANTHROPIC_API_KEY=... npm run try-agent
//
// ANTHROPIC_BASE_URL and MODEL are optional.
import { validateChart } from "flint-chart/validate";
import { compileElm } from "./compile-elm.js";

const {
  ANTHROPIC_API_KEY: key,
  ANTHROPIC_BASE_URL: base = "https://api.anthropic.com",
  MODEL: model = "claude-sonnet-5-6",
} = process.env;
if (!key) throw new Error("Set ANTHROPIC_API_KEY.");

const questions = [
  "How did revenue develop in each region?",
  "Which region sells the most? Best first.",
  "Compare orders between regions, month by month, side by side.",
  "What share of each month's revenue came from each region?",
  "Do months with more orders have a higher return rate?",
  "Show revenue per region as horizontal bars.",
  "Give me a small chart of orders over time for each region.",
  "Is there a relation between staff and revenue?",
  "Show the total revenue for each month.",
  "Make a pie chart of orders by region.",
];

const { ports } = compileElm("TryAgent").init();
const schemas = await new Promise((resolve) =>
  ports.schemas.subscribe(resolve),
);
const tools = Object.entries(schemas).map(([name, input_schema]) => ({
  name,
  description: input_schema.description,
  input_schema,
}));

function check(tool, answer) {
  return new Promise((resolve) => {
    const listen = (result) => {
      ports.results.unsubscribe(listen);
      resolve(result);
    };
    ports.results.subscribe(listen);
    ports.answers.send({ tool, answer });
  });
}

async function ask(messages) {
  const response = await fetch(`${base}/v1/messages`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-api-key": key,
      "anthropic-version": "2023-06-01",
    },
    body: JSON.stringify({
      model,
      max_tokens: 4000,
      system:
        "You answer questions about sales by drawing one chart. If no chart can answer the question, say so instead.",
      tools,
      messages,
    }),
  });
  if (!response.ok)
    throw new Error(`${response.status} ${await response.text()}`);
  return response.json();
}

const counts = { first: 0, retry: 0, rejected: 0, declined: 0 };
for (const question of questions) {
  console.log(`\n# ${question}`);
  const messages = [{ role: "user", content: question }];
  let outcome = "rejected";
  for (const attempt of ["first", "retry"]) {
    const { content } = await ask(messages);
    const call = content.find((block) => block.type === "tool_use");
    if (!call) {
      console.log(
        `declined: ${content.map((block) => block.text ?? "").join("")}`,
      );
      outcome = "declined";
      break;
    }
    console.log(`${attempt}: ${call.name} ${JSON.stringify(call.input)}`);
    const { spec, problems } = await check(call.name, call.input);
    if (spec) {
      const { errors } = validateChart(spec, "vegalite");
      if (errors.length > 0)
        console.log("  Elm accepted what Flint rejects:", errors);
      outcome = attempt;
      break;
    }
    for (const problem of problems) console.log(`  problem: ${problem}`);
    messages.push(
      { role: "assistant", content },
      {
        role: "user",
        content: content
          .filter((block) => block.type === "tool_use")
          .map((block) => ({
            type: "tool_result",
            tool_use_id: block.id,
            is_error: true,
            content:
              block === call
                ? problems.join("\n")
                : "Only one chart at a time.",
          })),
      },
    );
  }
  counts[outcome] += 1;
}
console.log(
  `\n${model}: ${counts.first} accepted first time, ${counts.retry} after a retry, ${counts.rejected} rejected twice, ${counts.declined} declined, of ${questions.length}`,
);
