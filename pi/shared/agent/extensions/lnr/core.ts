// Line-range reader with authoritative line numbers. Pure Node, so it behaves
// the same on macOS and Windows: no shell, no awk, no perl.
import { readFile } from "node:fs/promises";

const MAX_LINES = 200;

export type Range = { start?: number; end?: number; toEnd?: boolean };

export type RangeResult = { text: string; start: number; end: number; total: number };

/** Read `file` and format the requested 1-based inclusive range. Throws on invalid input. */
export async function readRange(requested: string, file: string, range: Range): Promise<RangeResult> {
	const start = range.start ?? 1;
	if (!Number.isInteger(start) || start < 1) throw new Error(`start must be an integer >= 1, got ${range.start}`);

	let text: string;
	try {
		text = await readFile(file, "utf-8");
	} catch (error) {
		throw new Error(`Cannot read ${requested}: ${error instanceof Error ? error.message : String(error)}`);
	}

	const lines = text === "" ? [] : text.split("\n").map((line) => line.replace(/\r$/, ""));
	if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
	const total = lines.length;
	if (start > total) throw new Error(`ERR: invalid L${start}, file has ${total} lines`);

	const notes: string[] = [];
	let end = range.toEnd ? total : range.end ?? start;
	if (!Number.isInteger(end)) throw new Error(`end must be an integer, got ${range.end}`);
	if (end < start) throw new Error(`ERR: invalid L${start}-L${end}, file has ${total} lines`);
	if (end > total) {
		notes.push(`clamped to EOF (${total})`);
		end = total;
	}
	if (end - start + 1 > MAX_LINES) {
		notes.push(`clamped to ${MAX_LINES} lines; use read in chunks for a longer range`);
		end = start + MAX_LINES - 1;
	}

	const out = [`# ${requested} L${start}-L${end} of ${total}`];
	for (let i = start; i <= end; i++) out.push(`${i}|${lines[i - 1]}`);
	for (const note of notes) out.push(`NOTE: ${note}`);
	return { text: out.join("\n"), start, end, total };
}
