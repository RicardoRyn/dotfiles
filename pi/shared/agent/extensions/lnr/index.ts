import { resolve } from "node:path";
import { Type } from "typebox";
import { type ExtensionAPI, defineTool } from "@earendil-works/pi-coding-agent";
import { readRange } from "./core.ts";

export const lnrTool = defineTool({
	name: "lnr",
	label: "lnr",
	description:
		"Print a file's lines with their real line numbers. Output starts with `# <path> L<start>-L<end> of <total>`, then `<lineno>|<text>`, then any `NOTE:` clamp messages.",
	promptSnippet: "Read a file's line range with authoritative line numbers",
	promptGuidelines: ["Use lnr when line numbers matter; read output carries none, so never guess them."],
	parameters: Type.Object({
		path: Type.String({ description: "File to read (relative or absolute)" }),
		start: Type.Optional(Type.Number({ description: "First line, 1-based (default 1)" })),
		end: Type.Optional(Type.Number({ description: "Last line, inclusive (default start)" })),
		to_end: Type.Optional(Type.Boolean({ description: "Read to the last line instead of stopping at end" })),
	}),
	async execute(_toolCallId, params, _signal, _onUpdate, ctx) {
		const requested = params.path.replace(/^@/, "");
		const result = await readRange(requested, resolve(ctx.cwd, requested), {
			start: params.start,
			end: params.end,
			toEnd: params.to_end,
		});
		return {
			content: [{ type: "text", text: result.text }],
			details: { path: requested, start: result.start, end: result.end, total: result.total },
		};
	},
});

export default function (pi: ExtensionAPI) {
	pi.registerTool(lnrTool);
}
