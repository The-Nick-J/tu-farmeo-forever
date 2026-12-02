// Make 0%-100% gain variants of the GPL-3.0 reward sounds in Sounds/Sources.
// Run with: node tools/generate-reward-sounds.js
const fs = require("node:fs");
const path = require("node:path");

const root = path.join(__dirname, "..");
const sourceDir = path.join(root, "Sounds", "Sources");
const outputDir = path.join(root, "Sounds");

function wavData(buffer) {
  if (buffer.toString("ascii", 0, 4) !== "RIFF" || buffer.toString("ascii", 8, 12) !== "WAVE") {
    throw new Error("Expected a RIFF/WAVE source file");
  }
  if (buffer.readUInt16LE(20) !== 1 || buffer.readUInt16LE(34) !== 16) {
    throw new Error("Expected uncompressed 16-bit PCM audio");
  }
  let offset = 12;
  while (offset + 8 <= buffer.length) {
    const chunk = buffer.toString("ascii", offset, offset + 4);
    const size = buffer.readUInt32LE(offset + 4);
    if (chunk === "data") return { offset: offset + 8, size };
    offset += 8 + size + (size % 2);
  }
  throw new Error("WAV has no data chunk");
}

for (const stem of ["CoinDrop", "CoinShower"]) {
  const original = fs.readFileSync(path.join(sourceDir, `${stem}.wav`));
  const { offset, size } = wavData(original);
  let peak = 0;
  for (let index = offset; index + 1 < offset + size; index += 2) {
    peak = Math.max(peak, Math.abs(original.readInt16LE(index) / 32768));
  }
  const normalization = peak > 0 ? 0.94 / peak : 1;
  for (let volume = 0; volume <= 100; volume += 10) {
    const copy = Buffer.from(original);
    const gain = volume / 100;
    for (let index = offset; index + 1 < offset + size; index += 2) {
      const scaled = Math.max(-32768, Math.min(32767, Math.round(original.readInt16LE(index) * normalization * gain)));
      copy.writeInt16LE(scaled, index);
    }
    const suffix = String(volume).padStart(2, "0");
    fs.rmSync(path.join(outputDir, `${stem}_${suffix}.wav`), { force: true });
    fs.writeFileSync(path.join(outputDir, `Survivor${stem}_v2_${suffix}.wav`), copy);
  }
}

console.log("Generated 22 GPL-3.0 reward sound variants.");
