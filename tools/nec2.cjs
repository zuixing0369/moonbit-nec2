#!/usr/bin/env node
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");

const MAX_INPUT_BYTES = 16 * 1024 * 1024; // 16 MiB fail-closed input guard

const HELP_TEXT = `moonbit-nec2 CLI (Pure MoonBit NEC-2 Wire Antenna MoM Electromagnetic Solver)

Usage:
  node tools/nec2.cjs --help
  node tools/nec2.cjs inspect [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs solve [--freq <MHz>] [--z0 <ohm>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs sweep [--z0 <ohm>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs pattern [--freq <MHz>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs near-field [--freq <MHz>] [--point <x,y,z>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs rcs [--freq <MHz>] [--theta <deg>] [--phi <deg>] [--eta <deg>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs s1p [--z0 <ohm>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs two-port [--z0 <ohm>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs s2p [--z0 <ohm>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs multi-port [--z0 <ohm>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs snp [--z0 <ohm>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs audit [--z0 <ohm>] [--max-poynting <rel>] [--max-residual <rel>] [--max-seg-lambda <r>] [--max-radius-ratio <r>] [--min-efficiency <e>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs diff [--z0 <ohm>] [--max-z-rel <rel>] [--max-vswr <d>] [--max-gain-db <d>] [--out <file> [--exclusive]] <fileA> <fileB>
  node tools/nec2.cjs render-svg [--mode <polar|smith|vswr>] [--z0 <ohm>] [--title <text>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/nec2.cjs render-html [--z0 <ohm>] [--title <text>] [--out <file> [--exclusive]] <input | --stdin | ->

Options:
  --stdin              Read .nec card deck bytes from stdin (equivalent to '-')
  --freq <MHz>         Target single frequency in MHz (default: center of deck FR sweep)
  --z0 <ohm>           Reference characteristic impedance in ohms (default: 50.0)
  --point <x,y,z>      Single Cartesian observation point in meters for near-field (otherwise uses deck NE/NH cards)
  --theta <deg>        Incident polar angle in degrees for rcs (overrides deck EX 1 / default 90)
  --phi <deg>          Incident azimuth angle in degrees for rcs (overrides deck EX 1 / default 0)
  --eta <deg>          Incident polarization tilt in degrees for rcs (overrides deck EX 1 / default 0)
  --mode <mode>        SVG chart mode for render-svg: polar (default), smith, or vswr
  --title <text>       Optional chart/report title override
  --out <file>         Write primary output to <file> (Touchstone .s1p/.s2p/.sNp / SVG / HTML / JSON)
  --exclusive          Publish --out atomically via temp file + fsync + hard-link; fail if target exists

Encoding & Safety:
  Raw bytes are decoded strictly in pure MoonBit (parse_nec_bytes): supports UTF-8, UTF-8 BOM,
  UTF-16 LE BOM, and UTF-16 BE BOM; enforces a 16 MiB maximum input size guard.

JSON Schema:
  All JSON responses include "schema": "moonbit.nec2.v1".

Exit codes:
  0  Success / valid / audit certified / diff within tolerance
  2  Usage, file I/O, >16 MiB guard, invalid UTF-8/UTF-16, exclusive output collision, or malformed .nec input
  3  Audit certification failed OR diff exceeded tolerance gate
`;

function loadCore() {
  const root = path.resolve(__dirname, "..");
  const candidates = [
    path.join(root, "_build", "js", "release", "build", "js", "js.js"),
    path.join(root, "_build", "js", "debug", "build", "js", "js.js"),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return require(p);
    }
  }
  console.error(
    "Compiled MoonBit JS bundle not found. Run: moon build --target js --release"
  );
  process.exit(2);
}

function toExactUint8Array(buf, label) {
  if (buf.length === 0) {
    console.error(`Empty input from ${label}`);
    process.exit(2);
  }
  if (buf.length > MAX_INPUT_BYTES) {
    console.error(
      `Input from ${label} exceeds 16 MiB safety limit (${buf.length} bytes > ${MAX_INPUT_BYTES} bytes)`
    );
    process.exit(2);
  }
  return new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength);
}

function readStdinBounded() {
  const chunks = [];
  let total = 0;
  const scratch = Buffer.allocUnsafe(65536);
  while (true) {
    let n = 0;
    try {
      n = fs.readSync(0, scratch, 0, scratch.length, null);
    } catch (err) {
      if (err && err.code === "EAGAIN") {
        continue;
      }
      if (err && err.code === "EOF") {
        break;
      }
      console.error(`Failed to read stdin: ${err.message}`);
      process.exit(2);
    }
    if (n === 0) break;
    total += n;
    if (total > MAX_INPUT_BYTES) {
      console.error(
        `Input from stdin exceeds 16 MiB safety limit (> ${MAX_INPUT_BYTES} bytes)`
      );
      process.exit(2);
    }
    chunks.push(Buffer.from(scratch.subarray(0, n)));
  }
  return Buffer.concat(chunks, total);
}

function readBytesInput(argPath) {
  const isStdin = argPath === "-" || argPath === "--stdin";
  if (isStdin) {
    return toExactUint8Array(readStdinBounded(), "stdin");
  }
  try {
    const st = fs.statSync(argPath);
    if (!st.isFile()) {
      console.error(`Input '${argPath}' is not a regular file`);
      process.exit(2);
    }
    if (st.size > MAX_INPUT_BYTES) {
      console.error(
        `Input file '${argPath}' exceeds 16 MiB safety limit (${st.size} bytes > ${MAX_INPUT_BYTES} bytes)`
      );
      process.exit(2);
    }
    const raw = fs.readFileSync(argPath);
    return toExactUint8Array(raw, `'${argPath}'`);
  } catch (err) {
    console.error(`Failed to read file '${argPath}': ${err.message}`);
    process.exit(2);
  }
}

function writeFileOutput(destPath, content, exclusive) {
  const resolved = path.resolve(destPath);
  const parent = path.dirname(resolved);
  const buf = Buffer.isBuffer(content) ? content : Buffer.from(content, "utf8");
  if (!exclusive) {
    try {
      fs.writeFileSync(resolved, buf);
      return;
    } catch (err) {
      console.error(`Failed to write '${destPath}': ${err.message}`);
      process.exit(2);
    }
  }
  const tmpName = `.nec2-tmp-${process.pid}-${crypto.randomBytes(6).toString("hex")}`;
  const tmpPath = path.join(parent, tmpName);
  let fd = null;
  let linked = false;
  try {
    fd = fs.openSync(tmpPath, "wx", 0o644);
    fs.writeFileSync(fd, buf);
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;
    fs.linkSync(tmpPath, resolved);
    linked = true;
  } catch (err) {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch (_) {}
    }
    try {
      if (fs.existsSync(tmpPath)) {
        fs.unlinkSync(tmpPath);
      }
    } catch (_) {}
    console.error(`Failed exclusive publish to '${destPath}': ${err.message}`);
    process.exit(2);
  }
  try {
    fs.unlinkSync(tmpPath);
  } catch (err) {
    console.error(
      `Published '${destPath}' but failed cleaning temp '${tmpPath}': ${err.message}`
    );
    process.exit(2);
  }
  if (!linked) {
    process.exit(2);
  }
}

function writeStdoutAndExit(text, exitCode) {
  process.stdout.on("error", (err) => {
    console.error(`stdout: ${err.message}`);
    process.exit(2);
  });
  process.stdout.write(text, () => {
    process.exit(exitCode);
  });
}

function parseFloatOpt(name, raw) {
  const n = Number(raw);
  if (!Number.isFinite(n)) {
    console.error(`Invalid numeric value for ${name}: '${raw}'`);
    process.exit(2);
  }
  return n;
}

function parseArgs(argv) {
  if (argv.length === 0 || argv.includes("--help") || argv.includes("-h")) {
    return { help: true, cmd: "", opts: {}, positional: [] };
  }
  const cmd = argv[0];
  const opts = {
    stdin: false,
    out: null,
    exclusive: false,
    freq: 0.0,
    z0: 50.0,
    mode: "polar",
    title: "",
    maxPoynting: 0.01,
    maxResidual: 1e-11,
    maxSegLambda: 0.15,
    maxRadiusRatio: 0.25,
    minEfficiency: 0.01,
    maxZRel: 1e-6,
    maxVswr: 0.05,
    maxGainDb: 0.05,
    point: null,
    theta: null,
    phi: null,
    eta: null,
  };
  const positional = [];

  const needVal = (flag, i) => {
    if (i + 1 >= argv.length) {
      console.error(`Option ${flag} requires a value`);
      process.exit(2);
    }
    return argv[i + 1];
  };

  for (let i = 1; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--stdin") {
      opts.stdin = true;
    } else if (a === "--exclusive") {
      opts.exclusive = true;
    } else if (a === "--out") {
      opts.out = needVal(a, i++);
    } else if (a === "--freq") {
      opts.freq = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--z0") {
      opts.z0 = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--mode") {
      opts.mode = needVal(a, i++);
    } else if (a === "--title") {
      opts.title = needVal(a, i++);
    } else if (a === "--max-poynting") {
      opts.maxPoynting = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--max-residual") {
      opts.maxResidual = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--max-seg-lambda") {
      opts.maxSegLambda = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--max-radius-ratio") {
      opts.maxRadiusRatio = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--min-efficiency") {
      opts.minEfficiency = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--max-z-rel") {
      opts.maxZRel = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--max-vswr") {
      opts.maxVswr = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--max-gain-db") {
      opts.maxGainDb = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--point") {
      const rawPt = needVal(a, i++);
      const parts = rawPt.split(",");
      if (parts.length !== 3) {
        console.error(`Invalid --point '${rawPt}' (expected x,y,z in meters)`);
        process.exit(2);
      }
      opts.point = [
        parseFloatOpt("--point.x", parts[0]),
        parseFloatOpt("--point.y", parts[1]),
        parseFloatOpt("--point.z", parts[2]),
      ];
    } else if (a === "--theta") {
      opts.theta = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--phi") {
      opts.phi = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "--eta") {
      opts.eta = parseFloatOpt(a, needVal(a, i++));
    } else if (a === "-") {
      positional.push("-");
    } else if (a.startsWith("--")) {
      console.error(`Unknown option: ${a}`);
      process.exit(2);
    } else {
      positional.push(a);
    }
  }
  if (opts.exclusive && !opts.out) {
    console.error("--exclusive requires --out <file>");
    process.exit(2);
  }
  return { cmd, opts, positional };
}

function getSingleInput(opts, positional) {
  if (opts.stdin && positional.length > 0) {
    console.error("Cannot pass both --stdin and a positional input path");
    process.exit(2);
  }
  if (opts.stdin) return readBytesInput("--stdin");
  if (positional.length !== 1) {
    console.error("Expected exactly 1 input path (or --stdin / -)");
    process.exit(2);
  }
  return readBytesInput(positional[0]);
}

function main() {
  const parsedArgs = parseArgs(process.argv.slice(2));
  if (parsedArgs.help) {
    writeStdoutAndExit(HELP_TEXT, 0);
    return;
  }
  const { cmd, opts, positional } = parsedArgs;
  const core = loadCore();

  if (cmd === "inspect") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.inspect_bytes_json(bytes);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "solve") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.solve_bytes_json(bytes, opts.freq, opts.z0);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "sweep") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.sweep_bytes_json(bytes, opts.z0);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "pattern") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.pattern_bytes_json(bytes, opts.freq);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "near-field") {
    const bytes = getSingleInput(opts, positional);
    const usePoint = opts.point !== null;
    const x = usePoint ? opts.point[0] : 0.0;
    const y = usePoint ? opts.point[1] : 0.0;
    const z = usePoint ? opts.point[2] : 0.0;
    const raw = core.near_field_bytes_json(bytes, opts.freq, x, y, z, usePoint);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "rcs") {
    const bytes = getSingleInput(opts, positional);
    const override =
      opts.theta !== null || opts.phi !== null || opts.eta !== null;
    const th = opts.theta !== null ? opts.theta : 90.0;
    const ph = opts.phi !== null ? opts.phi : 0.0;
    const et = opts.eta !== null ? opts.eta : 0.0;
    const raw = core.rcs_bytes_json(bytes, opts.freq, th, ph, et, override);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "s1p") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.export_s1p_bytes_json(bytes, opts.z0);
    const parsed = JSON.parse(raw);
    if (!parsed.ok) {
      writeStdoutAndExit(JSON.stringify(parsed, null, 2) + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, parsed.s1p, opts.exclusive);
      const summary = {
        ok: true,
        schema: parsed.schema,
        title: parsed.title,
        z0_ohm: parsed.z0_ohm,
        freq_count: parsed.freq_count,
        canonical_sha256_hex: parsed.canonical_sha256_hex,
        out_path: path.resolve(opts.out),
        bytes_written: Buffer.byteLength(parsed.s1p, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
      return;
    }
    writeStdoutAndExit(parsed.s1p, 0);
    return;
  }

  if (cmd === "two-port") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.two_port_bytes_json(bytes, opts.z0);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "s2p") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.export_s2p_bytes_json(bytes, opts.z0);
    const parsed = JSON.parse(raw);
    if (!parsed.ok) {
      writeStdoutAndExit(JSON.stringify(parsed, null, 2) + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, parsed.s2p, opts.exclusive);
      const summary = {
        ok: true,
        schema: parsed.schema,
        title: parsed.title,
        z0_ohm: parsed.z0_ohm,
        freq_count: parsed.freq_count,
        max_z_reciprocity_err: parsed.max_z_reciprocity_err,
        max_s_reciprocity_err: parsed.max_s_reciprocity_err,
        is_passive: parsed.is_passive,
        canonical_sha256_hex: parsed.canonical_sha256_hex,
        out_path: path.resolve(opts.out),
        bytes_written: Buffer.byteLength(parsed.s2p, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
      return;
    }
    writeStdoutAndExit(parsed.s2p, 0);
    return;
  }

  if (cmd === "multi-port") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.multi_port_bytes_json(bytes, opts.z0);
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    writeStdoutAndExit(pretty, 0);
    return;
  }

  if (cmd === "snp") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.export_snp_bytes_json(bytes, opts.z0);
    const parsed = JSON.parse(raw);
    if (!parsed.ok) {
      writeStdoutAndExit(JSON.stringify(parsed, null, 2) + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, parsed.snp, opts.exclusive);
      const summary = {
        ok: true,
        schema: parsed.schema,
        title: parsed.title,
        z0_ohm: parsed.z0_ohm,
        num_ports: parsed.num_ports,
        freq_count: parsed.freq_count,
        max_z_reciprocity_err: parsed.max_z_reciprocity_err,
        max_s_reciprocity_err: parsed.max_s_reciprocity_err,
        is_passive: parsed.is_passive,
        canonical_sha256_hex: parsed.canonical_sha256_hex,
        out_path: path.resolve(opts.out),
        bytes_written: Buffer.byteLength(parsed.snp, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
      return;
    }
    writeStdoutAndExit(parsed.snp, 0);
    return;
  }

  if (cmd === "audit") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.audit_bytes_json(
      bytes,
      opts.z0,
      opts.maxPoynting,
      opts.maxResidual,
      opts.maxSegLambda,
      opts.maxRadiusRatio,
      opts.minEfficiency
    );
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    const exitCode = parsed.certificate && parsed.certificate.certified ? 0 : 3;
    writeStdoutAndExit(pretty, exitCode);
    return;
  }

  if (cmd === "diff") {
    if (positional.length !== 2) {
      console.error("diff requires exactly 2 input files: <fileA> <fileB>");
      process.exit(2);
    }
    const bytesA = readBytesInput(positional[0]);
    const bytesB = readBytesInput(positional[1]);
    const raw = core.diff_bytes_json(
      bytesA,
      bytesB,
      opts.z0,
      opts.maxZRel,
      opts.maxVswr,
      opts.maxGainDb
    );
    const parsed = JSON.parse(raw);
    const pretty = JSON.stringify(parsed, null, 2) + "\n";
    if (!parsed.ok) {
      writeStdoutAndExit(pretty, 2);
      return;
    }
    if (opts.out) writeFileOutput(opts.out, pretty, opts.exclusive);
    const exitCode = parsed.diff && parsed.diff.within_tolerance ? 0 : 3;
    writeStdoutAndExit(pretty, exitCode);
    return;
  }

  if (cmd === "render-svg") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.render_svg_bytes_json(bytes, opts.mode, opts.title, opts.z0);
    const parsed = JSON.parse(raw);
    if (!parsed.ok) {
      writeStdoutAndExit(JSON.stringify(parsed, null, 2) + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, parsed.svg, opts.exclusive);
      const summary = {
        ok: true,
        schema: parsed.schema,
        mode: parsed.mode,
        out_path: path.resolve(opts.out),
        bytes_written: Buffer.byteLength(parsed.svg, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
      return;
    }
    writeStdoutAndExit(parsed.svg, 0);
    return;
  }

  if (cmd === "render-html") {
    const bytes = getSingleInput(opts, positional);
    const raw = core.render_html_bytes_json(bytes, opts.title, opts.z0);
    const parsed = JSON.parse(raw);
    if (!parsed.ok) {
      writeStdoutAndExit(JSON.stringify(parsed, null, 2) + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, parsed.html, opts.exclusive);
      const summary = {
        ok: true,
        schema: parsed.schema,
        certified: parsed.certified,
        canonical_sha256_hex: parsed.canonical_sha256_hex,
        out_path: path.resolve(opts.out),
        bytes_written: Buffer.byteLength(parsed.html, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
      return;
    }
    writeStdoutAndExit(parsed.html, 0);
    return;
  }

  console.error(`Unknown subcommand: '${cmd}'. Run with --help for usage.`);
  process.exit(2);
}

main();
