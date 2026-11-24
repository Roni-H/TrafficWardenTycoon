// Exports every script of a .rbxl place file to disk. Read-only for the place file.
//
//   node tools/export-place.mjs backups/place.rbxl            write files
//   node tools/export-place.mjs backups/place.rbxl --check    only compare with the files on disk
//
// Scripts Rojo manages go to src/, everything else to reference/ (never synced to Studio).
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const MANAGED = {
    "ReplicatedStorage.Shared": "src/shared",
    "ServerScriptService.Server": "src/server",
    "StarterPlayer.StarterPlayerScripts.Client": "src/client",
};
// Generated inside Studio by MapBaker, so the file must not overwrite it.
const NOT_SYNCED = new Set(["ReplicatedStorage.Shared.MapData"]);
const SCRIPT_SUFFIX = { Script: ".server.luau", LocalScript: ".client.luau", ModuleScript: ".luau" };

function lz4(src, size) {
    const out = Buffer.alloc(size);
    let i = 0, o = 0;
    while (i < src.length) {
        const token = src[i++];
        let literal = token >> 4;
        if (literal === 15) { let b; do { b = src[i++]; literal += b; } while (b === 255); }
        src.copy(out, o, i, i + literal);
        i += literal;
        o += literal;
        if (i >= src.length) break;
        const offset = src.readUInt16LE(i);
        i += 2;
        let length = token & 15;
        if (length === 15) { let b; do { b = src[i++]; length += b; } while (b === 255); }
        length += 4;
        for (let k = 0; k < length; k++, o++) out[o] = out[o - offset];
    }
    if (o !== size) throw new Error(`LZ4: expected ${size} bytes, got ${o}`);
    return out;
}

function* chunks(file) {
    if (file.subarray(0, 8).toString("latin1") !== "<roblox!") throw new Error("Not a binary .rbxl file");
    let at = 32;
    while (at < file.length) {
        const name = file.subarray(at, at + 4).toString("latin1").replace(/\0/g, "");
        const packed = file.readUInt32LE(at + 4);
        const size = file.readUInt32LE(at + 8);
        at += 16;
        const raw = file.subarray(at, at + (packed || size));
        at += packed || size;
        const isZstd = packed > 4 && raw.readUInt32LE(0) === 0xfd2fb528;
        yield [name, packed === 0 ? raw : isZstd ? zlib.zstdDecompressSync(raw) : lz4(raw, size)];
        if (name === "END") return;
    }
}

// Interleaved, zigzag-encoded, delta-accumulated int32 array.
function refs(buffer, at, count) {
    const out = new Array(count);
    let total = 0;
    for (let i = 0; i < count; i++) {
        const v = ((buffer[at + i] << 24) | (buffer[at + count + i] << 16) | (buffer[at + 2 * count + i] << 8) | buffer[at + 3 * count + i]) >>> 0;
        total += (v >>> 1) ^ -(v & 1);
        out[i] = total;
    }
    return out;
}

function readPlace(file) {
    const classes = new Map();
    const instances = new Map();
    const shared = [];
    for (const [name, data] of chunks(file)) {
        let at = 0;
        const str = () => {
            const length = data.readUInt32LE(at);
            const value = data.subarray(at + 4, at + 4 + length);
            at += 4 + length;
            return value;
        };
        if (name === "SSTR") {
            const count = data.readUInt32LE(4);
            at = 8;
            for (let i = 0; i < count; i++) { at += 16; shared.push(str()); }
        } else if (name === "INST") {
            const id = data.readInt32LE(0);
            at = 4;
            const className = str().toString();
            at += 1;
            const count = data.readInt32LE(at);
            const ids = refs(data, at + 4, count);
            classes.set(id, { className, ids });
            for (const ref of ids) instances.set(ref, { className, name: className, children: [] });
        } else if (name === "PROP") {
            const { className, ids } = classes.get(data.readInt32LE(0));
            at = 4;
            const prop = str().toString();
            if (prop !== "Name" && !(prop === "Source" && SCRIPT_SUFFIX[className])) continue;
            const type = data[at++];
            let values;
            if (type === 0x01) values = ids.map(() => str());
            else if (type === 0x1c) {
                const n = ids.length;
                values = ids.map((_, i) => shared[((data[at + i] << 24) | (data[at + n + i] << 16) | (data[at + 2 * n + i] << 8) | data[at + 3 * n + i]) >>> 0]);
            } else throw new Error(`Unsupported type ${type} for ${className}.${prop}`);
            ids.forEach((ref, i) => {
                if (prop === "Name") instances.get(ref).name = values[i].toString();
                else instances.get(ref).source = values[i];
            });
        } else if (name === "PRNT") {
            const count = data.readInt32LE(1);
            const child = refs(data, 5, count);
            const parent = refs(data, 5 + 4 * count, count);
            child.forEach((ref, i) => {
                const node = instances.get(ref);
                node.parent = instances.get(parent[i]);
                if (node.parent) node.parent.children.push(node);
            });
        }
    }
    return instances;
}

const fullName = (node) => (node.parent ? fullName(node.parent) + "." : "") + node.name;
const safe = (name) => name.replace(/[<>:"/\\|?*]/g, "_");

function targetFor(node) {
    const full = fullName(node);
    let base = "reference", names = [];
    for (let n = node; n; n = n.parent) names.unshift(n);
    if (!NOT_SYNCED.has(full)) {
        for (const [prefix, dir] of Object.entries(MANAGED)) {
            if (full.startsWith(prefix + ".")) {
                base = dir;
                names = names.slice(prefix.split(".").length);
            }
        }
    }
    const folders = names.slice(0, -1).map((n) => safe(n.name));
    const suffix = SCRIPT_SUFFIX[node.className];
    return path.join(base, ...folders, node.children.length > 0 ? path.join(safe(node.name), "init" + suffix) : safe(node.name) + suffix);
}

// Same checksum as the Luau snippet used to compare against live Studio.
function checksum(buffer) {
    let h = 5381;
    for (const byte of buffer) h = (Math.imul(h, 33) + byte) >>> 0;
    return h;
}

const [placePath, flag] = process.argv.slice(2);
if (!placePath) {
    console.error("Usage: node tools/export-place.mjs <place.rbxl> [--check]");
    process.exit(2);
}
const instances = readPlace(fs.readFileSync(placePath));
const scripts = [...instances.values()].filter((n) => SCRIPT_SUFFIX[n.className]);
console.log(`${instances.size} instances, ${scripts.length} scripts`);

const seen = new Map();
for (const node of scripts) {
    const target = targetFor(node);
    if (node.source === undefined) throw new Error("No source: " + fullName(node));
    if (seen.has(target)) throw new Error(`Two scripts map to ${target}: ${fullName(node)} and ${seen.get(target)}`);
    seen.set(target, fullName(node));
}
let changed = 0;
for (const node of scripts) {
    const target = targetFor(node);
    const file = path.join(ROOT, target);
    const same = fs.existsSync(file) && fs.readFileSync(file).equals(node.source);
    if (!same) changed++;
    console.log(`${same ? "same   " : flag === "--check" ? "DIFFERS" : "written"} ${target} ${node.source.length} ${checksum(node.source)}`);
    if (!same && flag !== "--check") {
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.writeFileSync(file, node.source);
    }
}
console.log(`${changed} file(s) ${flag === "--check" ? "differ" : "written"}`);
if (flag === "--check" && changed > 0) process.exit(1);
