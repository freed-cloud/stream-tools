// src/vendor/uqr.js
var QrCodeDataType = /* @__PURE__ */ ((QrCodeDataType2) => {
  QrCodeDataType2[QrCodeDataType2["Border"] = -1] = "Border";
  QrCodeDataType2[QrCodeDataType2["Data"] = 0] = "Data";
  QrCodeDataType2[QrCodeDataType2["Function"] = 1] = "Function";
  QrCodeDataType2[QrCodeDataType2["Position"] = 2] = "Position";
  QrCodeDataType2[QrCodeDataType2["Timing"] = 3] = "Timing";
  QrCodeDataType2[QrCodeDataType2["Alignment"] = 4] = "Alignment";
  return QrCodeDataType2;
})(QrCodeDataType || {});
var LOW = [0, 1];
var MEDIUM = [1, 0];
var QUARTILE = [2, 3];
var HIGH = [3, 2];
var EccMap = {
  L: LOW,
  M: MEDIUM,
  Q: QUARTILE,
  H: HIGH
};
var NUMERIC_REGEX = /^\d*$/;
var ALPHANUMERIC_REGEX = /^[A-Z0-9 $%*+./:-]*$/;
var ALPHANUMERIC_CHARSET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:";
var MIN_VERSION = 1;
var MAX_VERSION = 40;
var PENALTY_N1 = 3;
var PENALTY_N2 = 3;
var PENALTY_N3 = 40;
var PENALTY_N4 = 10;
var ECC_CODEWORDS_PER_BLOCK = [
  // Version: (note that index 0 is for padding, and is set to an illegal value)
  // 0,  1,  2,  3,  4,  5,  6,  7,  8,  9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40    Error correction level
  [-1, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
  // Low
  [-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28],
  // Medium
  [-1, 13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, 28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
  // Quartile
  [-1, 17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, 28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30]
  // High
];
var NUM_ERROR_CORRECTION_BLOCKS = [
  // Version: (note that index 0 is for padding, and is set to an illegal value)
  // 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40    Error correction level
  [-1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25],
  // Low
  [-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49],
  // Medium
  [-1, 1, 1, 2, 2, 4, 4, 6, 6, 8, 8, 8, 10, 12, 16, 12, 17, 16, 18, 21, 20, 23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62, 65, 68],
  // Quartile
  [-1, 1, 1, 2, 4, 4, 4, 5, 6, 8, 8, 11, 11, 16, 16, 18, 16, 19, 21, 25, 25, 25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74, 77, 81]
  // High
];
var QrCode = class {
  /* -- Constructor (low level) and fields -- */
  // Creates a new QR Code with the given version number,
  // error correction level, data codeword bytes, and mask number.
  // This is a low-level API that most users should not use directly.
  // A mid-level API is the encodeSegments() function.
  constructor(version, ecc, dataCodewords, msk) {
    this.version = version;
    this.ecc = ecc;
    if (version < MIN_VERSION || version > MAX_VERSION)
      throw new RangeError("Version value out of range");
    if (msk < -1 || msk > 7)
      throw new RangeError("Mask value out of range");
    this.size = version * 4 + 17;
    const row = Array.from({ length: this.size }).fill(false);
    for (let i = 0; i < this.size; i++) {
      this.modules.push(row.slice());
      this.types.push(row.map(() => 0));
    }
    this.drawFunctionPatterns();
    const allCodewords = this.addEccAndInterleave(dataCodewords);
    this.drawCodewords(allCodewords);
    if (msk === -1) {
      let minPenalty = 1e9;
      for (let i = 0; i < 8; i++) {
        this.applyMask(i);
        this.drawFormatBits(i);
        const penalty = this.getPenaltyScore();
        if (penalty < minPenalty) {
          msk = i;
          minPenalty = penalty;
        }
        this.applyMask(i);
      }
    }
    this.mask = msk;
    this.applyMask(msk);
    this.drawFormatBits(msk);
  }
  /* -- Fields -- */
  // The width and height of this QR Code, measured in modules, between
  // 21 and 177 (inclusive). This is equal to version * 4 + 17.
  size;
  // The index of the mask pattern used in this QR Code, which is between 0 and 7 (inclusive).
  // Even if a QR Code is created with automatic masking requested (mask = -1),
  // the resulting object still has a mask value between 0 and 7.
  mask;
  // The modules of this QR Code (false = light, true = dark).
  // Immutable after constructor finishes. Accessed through getModule().
  modules = [];
  types = [];
  /* -- Accessor methods -- */
  // Returns the color of the module (pixel) at the given coordinates, which is false
  // for light or true for dark. The top left corner has the coordinates (x=0, y=0).
  // If the given coordinates are out of bounds, then false (light) is returned.
  getModule(x, y) {
    return x >= 0 && x < this.size && y >= 0 && y < this.size && this.modules[y][x];
  }
  /* -- Private helper methods for constructor: Drawing function modules -- */
  // Reads this object's version field, and draws and marks all function modules.
  drawFunctionPatterns() {
    for (let i = 0; i < this.size; i++) {
      this.setFunctionModule(6, i, i % 2 === 0, QrCodeDataType.Timing);
      this.setFunctionModule(i, 6, i % 2 === 0, QrCodeDataType.Timing);
    }
    this.drawFinderPattern(3, 3);
    this.drawFinderPattern(this.size - 4, 3);
    this.drawFinderPattern(3, this.size - 4);
    const alignPatPos = this.getAlignmentPatternPositions();
    const numAlign = alignPatPos.length;
    for (let i = 0; i < numAlign; i++) {
      for (let j = 0; j < numAlign; j++) {
        if (!(i === 0 && j === 0 || i === 0 && j === numAlign - 1 || i === numAlign - 1 && j === 0))
          this.drawAlignmentPattern(alignPatPos[i], alignPatPos[j]);
      }
    }
    this.drawFormatBits(0);
    this.drawVersion();
  }
  // Draws two copies of the format bits (with its own error correction code)
  // based on the given mask and this object's error correction level field.
  drawFormatBits(mask) {
    const data = this.ecc[1] << 3 | mask;
    let rem = data;
    for (let i = 0; i < 10; i++)
      rem = rem << 1 ^ (rem >>> 9) * 1335;
    const bits = (data << 10 | rem) ^ 21522;
    for (let i = 0; i <= 5; i++)
      this.setFunctionModule(8, i, getBit(bits, i));
    this.setFunctionModule(8, 7, getBit(bits, 6));
    this.setFunctionModule(8, 8, getBit(bits, 7));
    this.setFunctionModule(7, 8, getBit(bits, 8));
    for (let i = 9; i < 15; i++)
      this.setFunctionModule(14 - i, 8, getBit(bits, i));
    for (let i = 0; i < 8; i++)
      this.setFunctionModule(this.size - 1 - i, 8, getBit(bits, i));
    for (let i = 8; i < 15; i++)
      this.setFunctionModule(8, this.size - 15 + i, getBit(bits, i));
    this.setFunctionModule(8, this.size - 8, true);
  }
  // Draws two copies of the version bits (with its own error correction code),
  // based on this object's version field, iff 7 <= version <= 40.
  drawVersion() {
    if (this.version < 7)
      return;
    let rem = this.version;
    for (let i = 0; i < 12; i++)
      rem = rem << 1 ^ (rem >>> 11) * 7973;
    const bits = this.version << 12 | rem;
    for (let i = 0; i < 18; i++) {
      const color = getBit(bits, i);
      const a = this.size - 11 + i % 3;
      const b = Math.floor(i / 3);
      this.setFunctionModule(a, b, color);
      this.setFunctionModule(b, a, color);
    }
  }
  // Draws a 9*9 finder pattern including the border separator,
  // with the center module at (x, y). Modules can be out of bounds.
  drawFinderPattern(x, y) {
    for (let dy = -4; dy <= 4; dy++) {
      for (let dx = -4; dx <= 4; dx++) {
        const dist = Math.max(Math.abs(dx), Math.abs(dy));
        const xx = x + dx;
        const yy = y + dy;
        if (xx >= 0 && xx < this.size && yy >= 0 && yy < this.size)
          this.setFunctionModule(xx, yy, dist !== 2 && dist !== 4, QrCodeDataType.Position);
      }
    }
  }
  // Draws a 5*5 alignment pattern, with the center module
  // at (x, y). All modules must be in bounds.
  drawAlignmentPattern(x, y) {
    for (let dy = -2; dy <= 2; dy++) {
      for (let dx = -2; dx <= 2; dx++) {
        this.setFunctionModule(
          x + dx,
          y + dy,
          Math.max(Math.abs(dx), Math.abs(dy)) !== 1,
          QrCodeDataType.Alignment
        );
      }
    }
  }
  // Sets the color of a module and marks it as a function module.
  // Only used by the constructor. Coordinates must be in bounds.
  setFunctionModule(x, y, isDark, type = QrCodeDataType.Function) {
    this.modules[y][x] = isDark;
    this.types[y][x] = type;
  }
  /* -- Private helper methods for constructor: Codewords and masking -- */
  // Returns a new byte string representing the given data with the appropriate error correction
  // codewords appended to it, based on this object's version and error correction level.
  addEccAndInterleave(data) {
    const ver = this.version;
    const ecl = this.ecc;
    if (data.length !== getNumDataCodewords(ver, ecl))
      throw new RangeError("Invalid argument");
    const numBlocks = NUM_ERROR_CORRECTION_BLOCKS[ecl[0]][ver];
    const blockEccLen = ECC_CODEWORDS_PER_BLOCK[ecl[0]][ver];
    const rawCodewords = Math.floor(getNumRawDataModules(ver) / 8);
    const numShortBlocks = numBlocks - rawCodewords % numBlocks;
    const shortBlockLen = Math.floor(rawCodewords / numBlocks);
    const blocks = [];
    const rsDiv = reedSolomonComputeDivisor(blockEccLen);
    for (let i = 0, k = 0; i < numBlocks; i++) {
      const dat = data.slice(k, k + shortBlockLen - blockEccLen + (i < numShortBlocks ? 0 : 1));
      k += dat.length;
      const ecc = reedSolomonComputeRemainder(dat, rsDiv);
      if (i < numShortBlocks)
        dat.push(0);
      blocks.push(dat.concat(ecc));
    }
    const result = [];
    for (let i = 0; i < blocks[0].length; i++) {
      blocks.forEach((block, j) => {
        if (i !== shortBlockLen - blockEccLen || j >= numShortBlocks)
          result.push(block[i]);
      });
    }
    return result;
  }
  // Draws the given sequence of 8-bit codewords (data and error correction) onto the entire
  // data area of this QR Code. Function modules need to be marked off before this is called.
  drawCodewords(data) {
    if (data.length !== Math.floor(getNumRawDataModules(this.version) / 8))
      throw new RangeError("Invalid argument");
    let i = 0;
    for (let right = this.size - 1; right >= 1; right -= 2) {
      if (right === 6)
        right = 5;
      for (let vert = 0; vert < this.size; vert++) {
        for (let j = 0; j < 2; j++) {
          const x = right - j;
          const upward = (right + 1 & 2) === 0;
          const y = upward ? this.size - 1 - vert : vert;
          if (!this.types[y][x] && i < data.length * 8) {
            this.modules[y][x] = getBit(data[i >>> 3], 7 - (i & 7));
            i++;
          }
        }
      }
    }
  }
  // XORs the codeword modules in this QR Code with the given mask pattern.
  // The function modules must be marked and the codeword bits must be drawn
  // before masking. Due to the arithmetic of XOR, calling applyMask() with
  // the same mask value a second time will undo the mask. A final well-formed
  // QR Code needs exactly one (not zero, two, etc.) mask applied.
  applyMask(mask) {
    if (mask < 0 || mask > 7)
      throw new RangeError("Mask value out of range");
    for (let y = 0; y < this.size; y++) {
      for (let x = 0; x < this.size; x++) {
        let invert;
        switch (mask) {
          case 0:
            invert = (x + y) % 2 === 0;
            break;
          case 1:
            invert = y % 2 === 0;
            break;
          case 2:
            invert = x % 3 === 0;
            break;
          case 3:
            invert = (x + y) % 3 === 0;
            break;
          case 4:
            invert = (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0;
            break;
          case 5:
            invert = x * y % 2 + x * y % 3 === 0;
            break;
          case 6:
            invert = (x * y % 2 + x * y % 3) % 2 === 0;
            break;
          case 7:
            invert = ((x + y) % 2 + x * y % 3) % 2 === 0;
            break;
          default:
            throw new Error("Unreachable");
        }
        if (!this.types[y][x] && invert)
          this.modules[y][x] = !this.modules[y][x];
      }
    }
  }
  // Calculates and returns the penalty score based on state of this QR Code's current modules.
  // This is used by the automatic mask choice algorithm to find the mask pattern that yields the lowest score.
  getPenaltyScore() {
    let result = 0;
    for (let y = 0; y < this.size; y++) {
      let runColor = false;
      let runX = 0;
      const runHistory = [0, 0, 0, 0, 0, 0, 0];
      for (let x = 0; x < this.size; x++) {
        if (this.modules[y][x] === runColor) {
          runX++;
          if (runX === 5)
            result += PENALTY_N1;
          else if (runX > 5)
            result++;
        } else {
          this.finderPenaltyAddHistory(runX, runHistory);
          if (!runColor)
            result += this.finderPenaltyCountPatterns(runHistory) * PENALTY_N3;
          runColor = this.modules[y][x];
          runX = 1;
        }
      }
      result += this.finderPenaltyTerminateAndCount(runColor, runX, runHistory) * PENALTY_N3;
    }
    for (let x = 0; x < this.size; x++) {
      let runColor = false;
      let runY = 0;
      const runHistory = [0, 0, 0, 0, 0, 0, 0];
      for (let y = 0; y < this.size; y++) {
        if (this.modules[y][x] === runColor) {
          runY++;
          if (runY === 5)
            result += PENALTY_N1;
          else if (runY > 5)
            result++;
        } else {
          this.finderPenaltyAddHistory(runY, runHistory);
          if (!runColor)
            result += this.finderPenaltyCountPatterns(runHistory) * PENALTY_N3;
          runColor = this.modules[y][x];
          runY = 1;
        }
      }
      result += this.finderPenaltyTerminateAndCount(runColor, runY, runHistory) * PENALTY_N3;
    }
    for (let y = 0; y < this.size - 1; y++) {
      for (let x = 0; x < this.size - 1; x++) {
        const color = this.modules[y][x];
        if (color === this.modules[y][x + 1] && color === this.modules[y + 1][x] && color === this.modules[y + 1][x + 1]) {
          result += PENALTY_N2;
        }
      }
    }
    let dark = 0;
    for (const row of this.modules)
      dark = row.reduce((sum, color) => sum + (color ? 1 : 0), dark);
    const total = this.size * this.size;
    const k = Math.ceil(Math.abs(dark * 20 - total * 10) / total) - 1;
    result += k * PENALTY_N4;
    return result;
  }
  /* -- Private helper functions -- */
  // Returns an ascending list of positions of alignment patterns for this version number.
  // Each position is in the range [0,177), and are used on both the x and y axes.
  // This could be implemented as lookup table of 40 variable-length lists of integers.
  getAlignmentPatternPositions() {
    if (this.version === 1) {
      return [];
    } else {
      const numAlign = Math.floor(this.version / 7) + 2;
      const step = this.version === 32 ? 26 : Math.ceil((this.version * 4 + 4) / (numAlign * 2 - 2)) * 2;
      const result = [6];
      for (let pos = this.size - 7; result.length < numAlign; pos -= step)
        result.splice(1, 0, pos);
      return result;
    }
  }
  // Can only be called immediately after a light run is added, and
  // returns either 0, 1, or 2. A helper function for getPenaltyScore().
  finderPenaltyCountPatterns(runHistory) {
    const n = runHistory[1];
    const core = n > 0 && runHistory[2] === n && runHistory[3] === n * 3 && runHistory[4] === n && runHistory[5] === n;
    return (core && runHistory[0] >= n * 4 && runHistory[6] >= n ? 1 : 0) + (core && runHistory[6] >= n * 4 && runHistory[0] >= n ? 1 : 0);
  }
  // Must be called at the end of a line (row or column) of modules. A helper function for getPenaltyScore().
  finderPenaltyTerminateAndCount(currentRunColor, currentRunLength, runHistory) {
    if (currentRunColor) {
      this.finderPenaltyAddHistory(currentRunLength, runHistory);
      currentRunLength = 0;
    }
    currentRunLength += this.size;
    this.finderPenaltyAddHistory(currentRunLength, runHistory);
    return this.finderPenaltyCountPatterns(runHistory);
  }
  // Pushes the given value to the front and drops the last value. A helper function for getPenaltyScore().
  finderPenaltyAddHistory(currentRunLength, runHistory) {
    if (runHistory[0] === 0)
      currentRunLength += this.size;
    runHistory.pop();
    runHistory.unshift(currentRunLength);
  }
};
function appendBits(val, len, bb) {
  if (len < 0 || len > 31 || val >>> len !== 0)
    throw new RangeError("Value out of range");
  for (let i = len - 1; i >= 0; i--)
    bb.push(val >>> i & 1);
}
function getBit(x, i) {
  return (x >>> i & 1) !== 0;
}
var QrSegment = class {
  // Creates a new QR Code segment with the given attributes and data.
  // The character count (numChars) must agree with the mode and the bit buffer length,
  // but the constraint isn't checked. The given bit buffer is cloned and stored.
  constructor(mode, numChars, bitData) {
    this.mode = mode;
    this.numChars = numChars;
    this.bitData = bitData;
    if (numChars < 0)
      throw new RangeError("Invalid argument");
    this.bitData = bitData.slice();
  }
  /* -- Methods -- */
  // Returns a new copy of the data bits of this segment.
  getData() {
    return this.bitData.slice();
  }
};
var MODE_NUMERIC = [1, 10, 12, 14];
var MODE_ALPHANUMERIC = [2, 9, 11, 13];
var MODE_BYTE = [4, 8, 16, 16];
function numCharCountBits(mode, ver) {
  return mode[Math.floor((ver + 7) / 17) + 1];
}
function makeBytes(data) {
  const bb = [];
  for (const b of data)
    appendBits(b, 8, bb);
  return new QrSegment(MODE_BYTE, data.length, bb);
}
function makeNumeric(digits) {
  if (!isNumeric(digits))
    throw new RangeError("String contains non-numeric characters");
  const bb = [];
  for (let i = 0; i < digits.length; ) {
    const n = Math.min(digits.length - i, 3);
    appendBits(Number.parseInt(digits.substring(i, i + n), 10), n * 3 + 1, bb);
    i += n;
  }
  return new QrSegment(MODE_NUMERIC, digits.length, bb);
}
function makeAlphanumeric(text) {
  if (!isAlphanumeric(text))
    throw new RangeError("String contains unencodable characters in alphanumeric mode");
  const bb = [];
  let i;
  for (i = 0; i + 2 <= text.length; i += 2) {
    let temp = ALPHANUMERIC_CHARSET.indexOf(text.charAt(i)) * 45;
    temp += ALPHANUMERIC_CHARSET.indexOf(text.charAt(i + 1));
    appendBits(temp, 11, bb);
  }
  if (i < text.length)
    appendBits(ALPHANUMERIC_CHARSET.indexOf(text.charAt(i)), 6, bb);
  return new QrSegment(MODE_ALPHANUMERIC, text.length, bb);
}
function makeSegments(text) {
  if (text === "")
    return [];
  else if (isNumeric(text))
    return [makeNumeric(text)];
  else if (isAlphanumeric(text))
    return [makeAlphanumeric(text)];
  else
    return [makeBytes(toUtf8ByteArray(text))];
}
function isNumeric(text) {
  return NUMERIC_REGEX.test(text);
}
function isAlphanumeric(text) {
  return ALPHANUMERIC_REGEX.test(text);
}
function getTotalBits(segs, version) {
  let result = 0;
  for (const seg of segs) {
    const ccbits = numCharCountBits(seg.mode, version);
    if (seg.numChars >= 1 << ccbits)
      return Number.POSITIVE_INFINITY;
    result += 4 + ccbits + seg.bitData.length;
  }
  return result;
}
function toUtf8ByteArray(str) {
  str = encodeURI(str);
  const result = [];
  for (let i = 0; i < str.length; i++) {
    if (str.charAt(i) !== "%") {
      result.push(str.charCodeAt(i));
    } else {
      result.push(Number.parseInt(str.substring(i + 1, i + 3), 16));
      i += 2;
    }
  }
  return result;
}
function getNumRawDataModules(ver) {
  if (ver < MIN_VERSION || ver > MAX_VERSION)
    throw new RangeError("Version number out of range");
  let result = (16 * ver + 128) * ver + 64;
  if (ver >= 2) {
    const numAlign = Math.floor(ver / 7) + 2;
    result -= (25 * numAlign - 10) * numAlign - 55;
    if (ver >= 7)
      result -= 36;
  }
  return result;
}
function getNumDataCodewords(ver, ecl) {
  return Math.floor(getNumRawDataModules(ver) / 8) - ECC_CODEWORDS_PER_BLOCK[ecl[0]][ver] * NUM_ERROR_CORRECTION_BLOCKS[ecl[0]][ver];
}
function reedSolomonComputeDivisor(degree) {
  if (degree < 1 || degree > 255)
    throw new RangeError("Degree out of range");
  const result = [];
  for (let i = 0; i < degree - 1; i++)
    result.push(0);
  result.push(1);
  let root = 1;
  for (let i = 0; i < degree; i++) {
    for (let j = 0; j < result.length; j++) {
      result[j] = reedSolomonMultiply(result[j], root);
      if (j + 1 < result.length)
        result[j] ^= result[j + 1];
    }
    root = reedSolomonMultiply(root, 2);
  }
  return result;
}
function reedSolomonComputeRemainder(data, divisor) {
  const result = divisor.map((_) => 0);
  for (const b of data) {
    const factor = b ^ result.shift();
    result.push(0);
    divisor.forEach((coef, i) => result[i] ^= reedSolomonMultiply(coef, factor));
  }
  return result;
}
function reedSolomonMultiply(x, y) {
  if (x >>> 8 !== 0 || y >>> 8 !== 0)
    throw new RangeError("Byte out of range");
  let z = 0;
  for (let i = 7; i >= 0; i--) {
    z = z << 1 ^ (z >>> 7) * 285;
    z ^= (y >>> i & 1) * x;
  }
  return z;
}
function encodeSegments(segs, ecl, minVersion = 1, maxVersion = 40, mask = -1, boostEcl = true) {
  if (!(MIN_VERSION <= minVersion && minVersion <= maxVersion && maxVersion <= MAX_VERSION) || mask < -1 || mask > 7) {
    throw new RangeError("Invalid value");
  }
  let version;
  let dataUsedBits;
  for (version = minVersion; ; version++) {
    const dataCapacityBits2 = getNumDataCodewords(version, ecl) * 8;
    const usedBits = getTotalBits(segs, version);
    if (usedBits <= dataCapacityBits2) {
      dataUsedBits = usedBits;
      break;
    }
    if (version >= maxVersion)
      throw new RangeError("Data too long");
  }
  for (const newEcl of [MEDIUM, QUARTILE, HIGH]) {
    if (boostEcl && dataUsedBits <= getNumDataCodewords(version, newEcl) * 8)
      ecl = newEcl;
  }
  const bb = [];
  for (const seg of segs) {
    appendBits(seg.mode[0], 4, bb);
    appendBits(seg.numChars, numCharCountBits(seg.mode, version), bb);
    for (const b of seg.getData())
      bb.push(b);
  }
  const dataCapacityBits = getNumDataCodewords(version, ecl) * 8;
  appendBits(0, Math.min(4, dataCapacityBits - bb.length), bb);
  appendBits(0, (8 - bb.length % 8) % 8, bb);
  for (let padByte = 236; bb.length < dataCapacityBits; padByte ^= 236 ^ 17)
    appendBits(padByte, 8, bb);
  const dataCodewords = Array.from({ length: Math.ceil(bb.length / 8) }, () => 0);
  bb.forEach((b, i) => dataCodewords[i >>> 3] |= b << 7 - (i & 7));
  return new QrCode(version, ecl, dataCodewords, mask);
}
function encode(data, options) {
  const {
    ecc = "L",
    boostEcc = false,
    minVersion = 1,
    maxVersion = 40,
    maskPattern = -1,
    border = 1
  } = options || {};
  const segment = typeof data === "string" ? makeSegments(data) : Array.isArray(data) ? [makeBytes(data)] : void 0;
  if (!segment)
    throw new Error(`uqr only supports encoding string and binary data, but got: ${typeof data}`);
  const qr = encodeSegments(
    segment,
    EccMap[ecc],
    minVersion,
    maxVersion,
    maskPattern,
    boostEcc
  );
  const result = addBorder({
    version: qr.version,
    maskPattern: qr.mask,
    size: qr.size,
    data: qr.modules,
    types: qr.types
  }, border);
  if (options?.invert)
    result.data = result.data.map((row) => row.map((mod) => !mod));
  options?.onEncoded?.(result);
  return result;
}
function addBorder(input, border = 1) {
  if (!border)
    return input;
  const { size } = input;
  const newSize = size + border * 2;
  input.size = newSize;
  input.data.forEach((row) => {
    for (let i = 0; i < border; i++) {
      row.unshift(false);
      row.push(false);
    }
  });
  for (let i = 0; i < border; i++) {
    input.data.unshift(Array.from({ length: newSize }, (_) => false));
    input.data.push(Array.from({ length: newSize }, (_) => false));
  }
  const b = QrCodeDataType.Border;
  input.types.forEach((row) => {
    for (let i = 0; i < border; i++) {
      row.unshift(b);
      row.push(b);
    }
  });
  for (let i = 0; i < border; i++) {
    input.types.unshift(Array.from({ length: newSize }, (_) => b));
    input.types.push(Array.from({ length: newSize }, (_) => b));
  }
  return input;
}

// src/account.js
var PBKDF2_RONDES = 1e5;
var SESSIE_DAGEN = 30;
var LOGIN_MINUTEN = 5;
var SETUP_MINUTEN = 30;
var MAX_FOUTEN = 5;
var SLOT_MINUTEN = 15;
var MAX_POGINGEN_TOKEN = 5;
var HERSTELCODES = 10;
var ISSUER = "Kliplab";
var RESET_MINUTEN = 30;
var RESET_WACHT_MINUTEN = 2;
var BEVESTIG_DAGEN = 7;
var MAIL_VAN = "Kliplab <kliplab@freddydenhaan.com>";
var enc = new TextEncoder();
var nu = () => Date.now();
async function account(request, env, pad) {
  if (!env.DB || !env.ACCOUNT_SLEUTEL) return json({ error: "niet_ingesteld", error_description: "Accounts zijn op deze server nog niet ingesteld." }, 503);
  if (!sleutelBytes(env.ACCOUNT_SLEUTEL)) {
    console.error("ACCOUNT_SLEUTEL is geen geldige sleutel van 32 bytes (base64 of hex).");
    return json({ error: "niet_ingesteld", error_description: "Inloggen werkt nu even niet: de Kliplab-server is nog niet goed ingesteld." }, 503);
  }
  await zorgVoorSchema(env);
  if (request.method === "GET" && pad === "/account/status") return json({ accounts: true, email: !!env.RESEND_API_KEY });
  if (request.method === "GET" && pad === "/account/ik") return ik(request, env);
  if (request.method === "GET" && pad === "/account/email/bevestig") return emailBevestigen(env, new URL(request.url).searchParams.get("t"));
  if (request.method !== "POST") return json({ error: "not_found" }, 404);
  const body = await leesJson(request);
  const basis = new URL(request.url).origin;
  switch (pad) {
    case "/account/registreer":
      return registreer(env, body);
    case "/account/registreer/bevestig":
      return bevestig(env, body, basis);
    case "/account/login":
      return login(env, body);
    case "/account/login/code":
      return loginCode(env, body);
    case "/account/uitloggen":
      return uitloggen(request, env);
    case "/account/wachtwoord/vergeten":
      return wachtwoordVergeten(env, body);
    case "/account/wachtwoord/nieuw":
      return wachtwoordNieuw(env, body);
    case "/account/email/opnieuw":
      return emailOpnieuw(request, env, basis);
    default:
      return json({ error: "not_found" }, 404);
  }
}
async function sessieGebruiker(request, env) {
  const t = bearer(request);
  if (!t || !env.DB) return null;
  const rij = await env.DB.prepare(
    "SELECT u.id, u.email FROM tokens t JOIN users u ON u.id = t.user_id WHERE t.hash = ? AND t.soort = 'sessie' AND t.verloopt > ? AND u.totp_actief = 1"
  ).bind(await sha256Hex(t), nu()).first();
  return rij ? { id: rij.id, email: rij.email } : null;
}
async function registreer(env, b) {
  const email = normEmail(b.email);
  if (!email) return fout("ongeldig_email", "Vul een geldig e-mailadres in.");
  const pwFout = checkWachtwoord(b.wachtwoord, email);
  if (pwFout) return fout("zwak_wachtwoord", pwFout);
  const bestaand = await env.DB.prepare("SELECT id, totp_actief, gemaakt, pw_hash, pw_zout, pw_rondes FROM users WHERE email = ?").bind(email).first();
  if (bestaand) {
    if (bestaand.totp_actief) return fout("bestaat_al", "Er is al een account met dit e-mailadres. Log in.", 409);
    const zelfde = await wachtwoordKlopt(bestaand, b.wachtwoord);
    if (!zelfde && nu() - bestaand.gemaakt < SETUP_MINUTEN * 6e4) return fout("bestaat_al", "Er is al een account met dit e-mailadres. Log in.", 409);
    await verwijderGebruiker(env, bestaand.id);
  }
  const zout = randomBytes(16);
  const hash = await pbkdf2(b.wachtwoord, zout, PBKDF2_RONDES);
  const geheim = randomBytes(20);
  const geheimEnc = await versleutel(env, geheim);
  const r = await env.DB.prepare(
    "INSERT INTO users (email, pw_hash, pw_zout, pw_rondes, totp_enc, totp_actief, laatste_stap, fouten, slot_tot, gemaakt) VALUES (?, ?, ?, ?, ?, 0, 0, 0, 0, ?)"
  ).bind(email, b64(hash), b64(zout), PBKDF2_RONDES, geheimEnc, nu()).run();
  const userId = r.meta?.last_row_id;
  const setup = await maakToken(env, userId, "setup", SETUP_MINUTEN * 6e4);
  const g32 = base32(geheim);
  const otpauth = `otpauth://totp/${encodeURIComponent(ISSUER + ":" + email)}?secret=${g32}&issuer=${ISSUER}&algorithm=SHA1&digits=6&period=30`;
  const qr = encode(otpauth, { ecc: "M", border: 0 }).data.map((rij) => rij.map((x) => x ? "1" : "0").join(""));
  return json({ setup_token: setup, geheim: g32, otpauth, qr });
}
async function bevestig(env, b, basis) {
  const tok = await pakToken(env, b.setup_token, "setup");
  if (!tok) return fout("verlopen", "De instelling is verlopen. Begin opnieuw met een account maken.", 401);
  const u = await env.DB.prepare("SELECT * FROM users WHERE id = ?").bind(tok.user_id).first();
  const stap = await checkTotp(env, u, b.code);
  if (!stap) return await codeFout(env, tok, "De code klopt niet. Kijk of de tijd op je telefoon goed staat en probeer de nieuwste code.");
  await env.DB.prepare("UPDATE users SET totp_actief = 1, laatste_stap = ? WHERE id = ?").bind(stap, u.id).run();
  await env.DB.prepare("DELETE FROM tokens WHERE hash = ?").bind(tok.hash).run();
  const herstelcodes = await maakHerstelcodes(env, u.id);
  const sessie = await maakToken(env, u.id, "sessie", SESSIE_DAGEN * 864e5);
  await stuurBevestiging(env, u, basis);
  return json({ sessie, verloopt: nu() + SESSIE_DAGEN * 864e5, herstelcodes });
}
async function login(env, b) {
  const email = normEmail(b.email);
  const u = email ? await env.DB.prepare("SELECT * FROM users WHERE email = ?").bind(email).first() : null;
  const algemeen = () => fout("onjuist", "E-mailadres of wachtwoord klopt niet.", 401);
  if (u && u.slot_tot > nu()) return opSlot(u);
  if (!u || typeof b.wachtwoord !== "string") {
    await pbkdf2(String(b.wachtwoord || ""), randomBytes(16), PBKDF2_RONDES);
    return algemeen();
  }
  if (!await wachtwoordKlopt(u, b.wachtwoord)) {
    if (u.totp_actief) await telFout(env, u);
    return algemeen();
  }
  if (!u.totp_actief) return fout("niet_afgemaakt", "Je account is nog niet af: de authenticator-app is nog niet gekoppeld.", 409);
  const login_token = await maakToken(env, u.id, "login", LOGIN_MINUTEN * 6e4);
  return json({ login_token });
}
async function loginCode(env, b) {
  const tok = await pakToken(env, b.login_token, "login");
  if (!tok) return fout("verlopen", "Dit duurde te lang. Log opnieuw in.", 401);
  const u = await env.DB.prepare("SELECT * FROM users WHERE id = ?").bind(tok.user_id).first();
  if (!u || !u.totp_actief) return fout("verlopen", "Log opnieuw in.", 401);
  if (u.slot_tot > nu()) return opSlot(u);
  if (b.herstelcode) {
    const h = await sha256Hex(normHerstel(b.herstelcode));
    const r = await env.DB.prepare("UPDATE herstelcodes SET gebruikt = ? WHERE user_id = ? AND hash = ? AND gebruikt = 0").bind(nu(), u.id, h).run();
    if (!r.meta?.changes) {
      await telFout(env, u);
      return await codeFout(env, tok, "Deze herstelcode klopt niet of is al gebruikt.");
    }
  } else {
    const stap = await checkTotp(env, u, b.code);
    if (!stap) {
      await telFout(env, u);
      return await codeFout(env, tok, "De code klopt niet. Probeer de nieuwste code uit je authenticator-app.");
    }
    await env.DB.prepare("UPDATE users SET laatste_stap = ? WHERE id = ?").bind(stap, u.id).run();
  }
  await env.DB.prepare("UPDATE users SET fouten = 0, slot_tot = 0 WHERE id = ?").bind(u.id).run();
  await env.DB.prepare("DELETE FROM tokens WHERE hash = ? OR (user_id = ? AND verloopt < ?)").bind(tok.hash, u.id, nu()).run();
  const sessie = await maakToken(env, u.id, "sessie", SESSIE_DAGEN * 864e5);
  return json({ sessie, verloopt: nu() + SESSIE_DAGEN * 864e5, herstelcodes_over: await herstelOver(env, u.id) });
}
async function ik(request, env) {
  const g = await sessieGebruiker(request, env);
  if (!g) return fout("geen_sessie", "Log opnieuw in.", 401);
  const u = await env.DB.prepare("SELECT email_bevestigd FROM users WHERE id = ?").bind(g.id).first();
  return json({ email: g.email, herstelcodes_over: await herstelOver(env, g.id), email_bevestigd: !!(u && u.email_bevestigd) });
}
async function wachtwoordVergeten(env, b) {
  if (!env.RESEND_API_KEY) return fout("niet_ingesteld", "Wachtwoord herstellen per e-mail werkt nog niet. Neem contact op via freddydenhaan.com.", 503);
  const email = normEmail(b.email);
  if (!email) return fout("ongeldig_email", "Vul een geldig e-mailadres in.");
  const ok = json({ ok: true });
  const u = await env.DB.prepare("SELECT * FROM users WHERE email = ? AND totp_actief = 1").bind(email).first();
  if (!u) return ok;
  const recent = await env.DB.prepare("SELECT COUNT(*) AS n FROM tokens WHERE user_id = ? AND soort = 'reset' AND verloopt > ?").bind(u.id, nu() + (RESET_MINUTEN - RESET_WACHT_MINUTEN) * 6e4).first();
  if (recent && recent.n) return ok;
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort = 'reset'").bind(u.id).run();
  const code = maakMailcode();
  await env.DB.prepare("INSERT INTO tokens (hash, user_id, soort, verloopt, pogingen) VALUES (?, ?, 'reset', ?, 0)").bind(await sha256Hex("reset:" + u.id + ":" + code.replace("-", "")), u.id, nu() + RESET_MINUTEN * 6e4).run();
  const tekst2 = `Hoi,

Je hebt gevraagd om een nieuw wachtwoord voor Kliplab. Vul deze code in Kliplab in:

    ${code}

De code werkt ${RESET_MINUTEN} minuten. Daarna heb je nog steeds de code uit je authenticator-app nodig om in te loggen.

Heb je dit niet zelf gevraagd? Dan kun je deze mail negeren: je wachtwoord blijft hetzelfde.

Kliplab`;
  const verstuurd = await stuurMail(env, email, "Je code voor een nieuw Kliplab-wachtwoord", tekst2);
  if (!verstuurd) return fout("mail_mislukt", "De e-mail kon nu niet worden verstuurd. Probeer het over een paar minuten opnieuw.", 502);
  return ok;
}
async function wachtwoordNieuw(env, b) {
  const email = normEmail(b.email);
  const u = email ? await env.DB.prepare("SELECT * FROM users WHERE email = ? AND totp_actief = 1").bind(email).first() : null;
  const ongeldig = () => fout("onjuiste_code", "Deze code klopt niet of is verlopen. Vraag een nieuwe aan.", 401);
  if (!u) return ongeldig();
  if (u.slot_tot > nu()) return opSlot(u);
  const code = String(b.code || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
  const tok = code ? await env.DB.prepare("SELECT * FROM tokens WHERE hash = ? AND soort = 'reset' AND user_id = ?").bind(await sha256Hex("reset:" + u.id + ":" + code), u.id).first() : null;
  if (!tok || tok.verloopt < nu()) {
    await telFout(env, u);
    return ongeldig();
  }
  const pwFout = checkWachtwoord(b.wachtwoord, email);
  if (pwFout) return fout("zwak_wachtwoord", pwFout);
  const zout = randomBytes(16);
  const hash = await pbkdf2(b.wachtwoord, zout, PBKDF2_RONDES);
  await env.DB.prepare("UPDATE users SET pw_hash = ?, pw_zout = ?, pw_rondes = ?, fouten = 0, slot_tot = 0, email_bevestigd = 1 WHERE id = ?").bind(b64(hash), b64(zout), PBKDF2_RONDES, u.id).run();
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort IN ('reset', 'sessie', 'login')").bind(u.id).run();
  await stuurMail(
    env,
    email,
    "Je Kliplab-wachtwoord is gewijzigd",
    "Hoi,\n\nHet wachtwoord van je Kliplab-account is zojuist gewijzigd. Was jij dit niet? Neem dan meteen contact op via freddydenhaan.com.\n\nKliplab"
  );
  return json({ ok: true });
}
async function emailOpnieuw(request, env, basis) {
  const g = await sessieGebruiker(request, env);
  if (!g) return fout("geen_sessie", "Log opnieuw in.", 401);
  if (!env.RESEND_API_KEY) return fout("niet_ingesteld", "E-mail versturen werkt nog niet op deze server.", 503);
  const u = await env.DB.prepare("SELECT * FROM users WHERE id = ?").bind(g.id).first();
  if (u.email_bevestigd) return json({ ok: true, al_bevestigd: true });
  const recent = await env.DB.prepare("SELECT COUNT(*) AS n FROM tokens WHERE user_id = ? AND soort = 'email' AND verloopt > ?").bind(u.id, nu() + (BEVESTIG_DAGEN * 1440 - RESET_WACHT_MINUTEN) * 6e4).first();
  if (recent && recent.n) return json({ ok: true });
  if (!await stuurBevestiging(env, u, basis)) return fout("mail_mislukt", "De e-mail kon nu niet worden verstuurd. Probeer het later opnieuw.", 502);
  return json({ ok: true });
}
async function stuurBevestiging(env, u, basis) {
  if (!env.RESEND_API_KEY || !u || u.email_bevestigd) return false;
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort = 'email'").bind(u.id).run();
  const t = await maakToken(env, u.id, "email", BEVESTIG_DAGEN * 864e5);
  const link = basis + "/account/email/bevestig?t=" + encodeURIComponent(t);
  return stuurMail(
    env,
    u.email,
    "Bevestig je e-mailadres voor Kliplab",
    `Hoi,

Welkom bij Kliplab! Klik op deze link om je e-mailadres te bevestigen:

${link}

Dan kun je je wachtwoord herstellen als je het ooit vergeet.

Heb je geen Kliplab-account gemaakt? Dan kun je deze mail negeren.

Kliplab`
  );
}
async function emailBevestigen(env, t) {
  const tok = await pakToken(env, t, "email");
  if (!tok) return pagina("Deze link werkt niet meer", "De link is verlopen of al gebruikt. Je kunt in Kliplab een nieuwe aanvragen.", 400);
  await env.DB.prepare("UPDATE users SET email_bevestigd = 1 WHERE id = ?").bind(tok.user_id).run();
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort = 'email'").bind(tok.user_id).run();
  return pagina("E-mailadres bevestigd", "Dank je! Je kunt dit venster sluiten en verder in Kliplab.");
}
async function stuurMail(env, aan, onderwerp, tekst2) {
  if (!env.RESEND_API_KEY) return false;
  try {
    const doFetch = env.__fetch || fetch;
    const r = await doFetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { authorization: "Bearer " + String(env.RESEND_API_KEY).trim(), "content-type": "application/json" },
      body: JSON.stringify({ from: env.MAIL_VAN || MAIL_VAN, to: [aan], subject: onderwerp, text: tekst2 })
    });
    if (!r.ok) console.error("Resend gaf", r.status, (await r.text()).slice(0, 300));
    return r.ok;
  } catch (e) {
    console.error("Mail versturen mislukt:", e && e.message);
    return false;
  }
}
function maakMailcode() {
  const tekens = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
  const c = Array.from(randomBytes(8), (x) => tekens[x % tekens.length]).join("");
  return c.slice(0, 4) + "-" + c.slice(4);
}
function pagina(kop, tekst2, status2 = 200) {
  const esc = (x) => String(x).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  const html = `<!DOCTYPE html><html lang="nl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(kop)} - Kliplab</title><style>body{margin:0;background:#07090D;color:#F2F5FA;font:16px/1.5 "Segoe UI",system-ui,sans-serif;display:grid;place-items:center;min-height:100vh}main{max-width:420px;padding:32px;background:#10141B;border:1px solid #222A37;border-radius:14px}h1{margin:0 0 8px;font-size:22px;color:#C8F560}</style></head><body><main><h1>${esc(kop)}</h1><p>${esc(tekst2)}</p></main></body></html>`;
  return new Response(html, { status: status2, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}
var schemaKlaar = false;
async function zorgVoorSchema(env) {
  if (schemaKlaar) return;
  try {
    await env.DB.prepare("ALTER TABLE users ADD COLUMN email_bevestigd INTEGER NOT NULL DEFAULT 0").run();
  } catch {
  }
  schemaKlaar = true;
}
async function uitloggen(request, env) {
  const t = bearer(request);
  if (t) await env.DB.prepare("DELETE FROM tokens WHERE hash = ? AND soort = 'sessie'").bind(await sha256Hex(t)).run();
  return json({ ok: true });
}
async function maakToken(env, userId, soort, ms) {
  const t = b64url(randomBytes(32));
  await env.DB.prepare("INSERT INTO tokens (hash, user_id, soort, verloopt, pogingen) VALUES (?, ?, ?, ?, 0)").bind(await sha256Hex(t), userId, soort, nu() + ms).run();
  return t;
}
async function pakToken(env, t, soort) {
  if (typeof t !== "string" || !t) return null;
  const h = await sha256Hex(t);
  const r = await env.DB.prepare("SELECT * FROM tokens WHERE hash = ? AND soort = ?").bind(h, soort).first();
  if (!r) return null;
  if (r.verloopt < nu() || r.pogingen >= MAX_POGINGEN_TOKEN) {
    await env.DB.prepare("DELETE FROM tokens WHERE hash = ?").bind(h).run();
    return null;
  }
  return r;
}
async function codeFout(env, tok, tekst2) {
  await env.DB.prepare("UPDATE tokens SET pogingen = pogingen + 1 WHERE hash = ?").bind(tok.hash).run();
  const over = MAX_POGINGEN_TOKEN - tok.pogingen - 1;
  return fout("onjuiste_code", over > 0 ? tekst2 : "Te vaak een verkeerde code. Begin opnieuw.", 401);
}
async function telFout(env, u) {
  const f = (u.fouten || 0) + 1;
  const slot = f >= MAX_FOUTEN ? nu() + SLOT_MINUTEN * 6e4 : 0;
  await env.DB.prepare("UPDATE users SET fouten = ?, slot_tot = ? WHERE id = ?").bind(slot ? 0 : f, slot, u.id).run();
}
function opSlot(u) {
  const min = Math.max(1, Math.ceil((u.slot_tot - nu()) / 6e4));
  return fout("op_slot", `Te veel mislukte pogingen. Probeer het over ${min} minuten opnieuw.`, 429);
}
async function verwijderGebruiker(env, id) {
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ?").bind(id).run();
  await env.DB.prepare("DELETE FROM herstelcodes WHERE user_id = ?").bind(id).run();
  await env.DB.prepare("DELETE FROM users WHERE id = ?").bind(id).run();
}
async function maakHerstelcodes(env, userId) {
  await env.DB.prepare("DELETE FROM herstelcodes WHERE user_id = ?").bind(userId).run();
  const tekens = "abcdefghjkmnpqrstuvwxyz23456789";
  const codes = [];
  for (let i = 0; i < HERSTELCODES; i++) {
    const b = randomBytes(10);
    const c = Array.from(b, (x) => tekens[x % tekens.length]).join("");
    codes.push(c.slice(0, 5) + "-" + c.slice(5));
    await env.DB.prepare("INSERT INTO herstelcodes (user_id, hash, gebruikt) VALUES (?, ?, 0)").bind(userId, await sha256Hex(c)).run();
  }
  return codes;
}
async function herstelOver(env, userId) {
  const r = await env.DB.prepare("SELECT COUNT(*) AS n FROM herstelcodes WHERE user_id = ? AND gebruikt = 0").bind(userId).first();
  return r ? r.n : 0;
}
var normHerstel = (c) => String(c).toLowerCase().replace(/[^a-z0-9]/g, "");
async function checkTotp(env, u, code) {
  code = String(code || "").replace(/\s/g, "");
  if (!/^\d{6}$/.test(code) || !u) return 0;
  const geheim = await ontsleutel(env, u.totp_enc);
  const stap = Math.floor(nu() / 3e4);
  for (const s of [stap, stap - 1, stap + 1]) {
    if (s <= (u.laatste_stap || 0)) continue;
    if (gelijk(enc.encode(await totp(geheim, s)), enc.encode(code))) return s;
  }
  return 0;
}
async function totp(geheim, stap) {
  const teller = new Uint8Array(8);
  let x = stap;
  for (let i = 7; i >= 0; i--) {
    teller[i] = x & 255;
    x = Math.floor(x / 256);
  }
  const k = await crypto.subtle.importKey("raw", geheim, { name: "HMAC", hash: "SHA-1" }, false, ["sign"]);
  const h = new Uint8Array(await crypto.subtle.sign("HMAC", k, teller));
  const o = h[19] & 15;
  const n = (h[o] & 127) << 24 | h[o + 1] << 16 | h[o + 2] << 8 | h[o + 3];
  return String(n % 1e6).padStart(6, "0");
}
async function wachtwoordKlopt(u, wachtwoord) {
  if (typeof wachtwoord !== "string" || !u.pw_hash) return false;
  return gelijk(await pbkdf2(wachtwoord, unb64(u.pw_zout), u.pw_rondes), unb64(u.pw_hash));
}
async function pbkdf2(wachtwoord, zout, rondes) {
  const k = await crypto.subtle.importKey("raw", enc.encode(wachtwoord), "PBKDF2", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: zout, iterations: rondes }, k, 256));
}
function sleutelBytes(waarde) {
  const s = String(waarde || "").trim().replace(/^["']+|["']+$/g, "").replace(/\s+/g, "");
  if (/^[0-9a-fA-F]{64}$/.test(s)) return Uint8Array.from(s.match(/../g), (h) => parseInt(h, 16));
  try {
    const raw = unb64(s.replace(/-/g, "+").replace(/_/g, "/"));
    return raw.length === 32 ? raw : null;
  } catch {
    return null;
  }
}
async function aesSleutel(env) {
  const raw = sleutelBytes(env.ACCOUNT_SLEUTEL);
  if (!raw) throw new Error("ACCOUNT_SLEUTEL moet 32 bytes (base64 of hex) zijn.");
  return crypto.subtle.importKey("raw", raw, "AES-GCM", false, ["encrypt", "decrypt"]);
}
async function versleutel(env, data) {
  const iv = randomBytes(12);
  const c = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv }, await aesSleutel(env), data));
  return b64(iv) + "." + b64(c);
}
async function ontsleutel(env, s) {
  const [iv, c] = String(s).split(".");
  return new Uint8Array(await crypto.subtle.decrypt({ name: "AES-GCM", iv: unb64(iv) }, await aesSleutel(env), unb64(c)));
}
function normEmail(e) {
  if (typeof e !== "string") return "";
  e = e.trim().toLowerCase();
  return e.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e) ? e : "";
}
function checkWachtwoord(w, email) {
  if (typeof w !== "string" || w.length < 10) return "Kies een wachtwoord van minstens 10 tekens.";
  if (w.length > 200) return "Dit wachtwoord is te lang.";
  if (w.toLowerCase() === email || /^(.)\1+$/.test(w) || /^(0123456789|1234567890|wachtwoord|password)/i.test(w)) return "Dit wachtwoord is te makkelijk te raden. Kies een ander.";
  return "";
}
function bearer(request) {
  const m = /^Bearer\s+(\S+)$/i.exec(request.headers.get("authorization") || "");
  return m ? m[1] : "";
}
function gelijk(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i];
  return d === 0;
}
function randomBytes(n) {
  return crypto.getRandomValues(new Uint8Array(n));
}
async function sha256Hex(s) {
  const h = new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(String(s))));
  return Array.from(h, (x) => x.toString(16).padStart(2, "0")).join("");
}
function b64(u) {
  let s = "";
  for (const x of u) s += String.fromCharCode(x);
  return btoa(s);
}
function unb64(s) {
  return Uint8Array.from(atob(String(s)), (c) => c.charCodeAt(0));
}
function b64url(u) {
  return b64(u).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");
}
function base32(u) {
  const a = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  let bits = 0, waarde = 0, s = "";
  for (const x of u) {
    waarde = waarde << 8 | x;
    bits += 8;
    while (bits >= 5) {
      s += a[waarde >>> bits - 5 & 31];
      bits -= 5;
    }
  }
  if (bits > 0) s += a[waarde << 5 - bits & 31];
  return s;
}
async function leesJson(request) {
  try {
    return await request.json() || {};
  } catch {
    return {};
  }
}
function fout(error, beschrijving, status2 = 400) {
  return json({ error, error_description: beschrijving }, status2);
}
function json(obj, status2 = 200) {
  return new Response(JSON.stringify(obj), { status: status2, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });
}

// src/abonnement.js
var GELDIG = /* @__PURE__ */ new Set(["active", "trialing", "past_due"]);
var MAX_LEEFTIJD_WEBHOOK = 5 * 60;
async function abonnement(request, env, pad) {
  if (!env.DB) return json2({ error: "niet_ingesteld", error_description: "Abonnementen zijn op deze server nog niet ingesteld." }, 503);
  if (pad === "/abonnement/paddle" && request.method === "POST") return webhook(request, env);
  const gebruiker = await sessieGebruiker(request, env);
  if (!gebruiker) return json2({ error: "niet_ingelogd", error_description: "Log eerst in met je Kliplab-account." }, 401);
  if (pad === "/abonnement" && request.method === "GET") return json2(await status(env, gebruiker.id));
  if (pad === "/abonnement/kopen" && request.method === "POST") return kopen(env, gebruiker);
  return json2({ error: "not_found" }, 404);
}
async function status(env, userId) {
  const rij = await env.DB.prepare("SELECT status, tot FROM abonnementen WHERE user_id = ?").bind(userId).first();
  if (!rij) return { actief: false, status: "geen", tot: null };
  return { actief: GELDIG.has(rij.status), status: rij.status, tot: rij.tot || null };
}
async function kopen(env, gebruiker, doFetch = fetch) {
  if (!env.PADDLE_API_KEY || !env.PADDLE_PRICE_ID) return json2({ error: "niet_ingesteld", error_description: "Betalen is nog niet ingesteld." }, 503);
  const huidig = await status(env, gebruiker.id);
  if (huidig.actief) return json2({ error: "al_actief", error_description: "Je hebt al een actief abonnement." }, 409);
  const r = await doFetch(paddleApi(env) + "/transactions", {
    method: "POST",
    headers: { authorization: "Bearer " + env.PADDLE_API_KEY, "content-type": "application/json" },
    body: JSON.stringify({ items: [{ price_id: env.PADDLE_PRICE_ID, quantity: 1 }], custom_data: { kliplab_user: String(gebruiker.id) } })
  });
  const j = await r.json().catch(() => ({}));
  const url = j && j.data && j.data.checkout && j.data.checkout.url;
  if (!r.ok || !url) return json2({ error: "paddle_fout", error_description: "De betaalpagina kon niet worden gemaakt. Probeer het later opnieuw." }, 502);
  return json2({ url });
}
async function webhook(request, env) {
  if (!env.PADDLE_WEBHOOK_SECRET) return json2({ error: "niet_ingesteld" }, 503);
  const ruw = await request.text();
  if (!await handtekeningKlopt(request.headers.get("paddle-signature"), ruw, env.PADDLE_WEBHOOK_SECRET)) {
    return json2({ error: "ongeldige_handtekening" }, 401);
  }
  let ev;
  try {
    ev = JSON.parse(ruw);
  } catch {
    return json2({ error: "ongeldig" }, 400);
  }
  if (!ev || typeof ev.event_type !== "string" || !ev.event_type.startsWith("subscription.")) return json2({ ok: true });
  const d = ev.data || {};
  const userId = Number(d.custom_data && d.custom_data.kliplab_user);
  if (!Number.isInteger(userId) || userId <= 0 || !d.id || !d.status) return json2({ ok: true, genegeerd: true });
  const tot = d.current_billing_period && d.current_billing_period.ends_at || null;
  const moment = Date.parse(ev.occurred_at || "") || Date.now();
  await env.DB.prepare(
    `INSERT INTO abonnementen (user_id, paddle_id, klant_id, status, tot, bijgewerkt) VALUES (?, ?, ?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET paddle_id = excluded.paddle_id, klant_id = excluded.klant_id, status = excluded.status,
       tot = excluded.tot, bijgewerkt = excluded.bijgewerkt WHERE excluded.bijgewerkt >= abonnementen.bijgewerkt`
  ).bind(userId, String(d.id), String(d.customer_id || ""), String(d.status), tot, moment).run();
  return json2({ ok: true });
}
async function handtekeningKlopt(kop, ruw, geheim, nuSec = Math.floor(Date.now() / 1e3)) {
  if (!kop) return false;
  const delen = Object.fromEntries(kop.split(";").map((s) => s.trim().split("=")).filter((a) => a.length === 2));
  const ts = Number(delen.ts);
  if (!Number.isFinite(ts) || Math.abs(nuSec - ts) > MAX_LEEFTIJD_WEBHOOK) return false;
  const h1s = kop.split(";").map((s) => s.trim()).filter((s) => s.startsWith("h1=")).map((s) => s.slice(3).toLowerCase());
  if (!h1s.length) return false;
  const verwacht = await hmacHex(geheim, delen.ts + ":" + ruw);
  return h1s.some((h) => gelijk2(h, verwacht));
}
function paddleApi(env) {
  return env.PADDLE_SANDBOX === "true" ? "https://sandbox-api.paddle.com" : "https://api.paddle.com";
}
async function hmacHex(geheim, tekst2) {
  const enc3 = new TextEncoder();
  const k = await crypto.subtle.importKey("raw", enc3.encode(geheim), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return [...new Uint8Array(await crypto.subtle.sign("HMAC", k, enc3.encode(tekst2)))].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function gelijk2(a, b) {
  if (a.length !== b.length) return false;
  let v = 0;
  for (let i = 0; i < a.length; i++) v |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return v === 0;
}
function json2(obj, s = 200) {
  return new Response(JSON.stringify(obj), { status: s, headers: { "content-type": "application/json; charset=utf-8" } });
}

// src/telefoon.js
var MAX_VIDEO = 40 * 1024 * 1024;
var MAX_CLIPS = 80;
var VIDEO_UREN = 6;
var KEUZES = /* @__PURE__ */ new Set(["goed", "afkeuren", "hook", "rustig", "opnieuw", "terug"]);
var DUIMEN = /* @__PURE__ */ new Set(["op", "neer", ""]);
var enc2 = new TextEncoder();
var schemaKlaar2 = false;
async function zorgVoorSchema2(env) {
  if (schemaKlaar2) return;
  await env.DB.prepare(`CREATE TABLE IF NOT EXISTS telefoon_clips (
    user_id INTEGER NOT NULL, naam TEXT NOT NULL, titel TEXT NOT NULL DEFAULT '', info TEXT NOT NULL DEFAULT '{}',
    versie INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'keuren', opdracht TEXT, nr INTEGER NOT NULL DEFAULT 0,
    duim TEXT NOT NULL DEFAULT '', grootte INTEGER NOT NULL DEFAULT 0, gemaakt INTEGER NOT NULL, bijgewerkt INTEGER NOT NULL,
    PRIMARY KEY (user_id, naam))`).run();
  schemaKlaar2 = true;
}
async function telefoon(request, env, pad) {
  if (!env.DB) return json3({ error: "niet_ingesteld", error_description: "Accounts zijn op deze server nog niet ingesteld." }, 503);
  await zorgVoorSchema2(env);
  const url = new URL(request.url);
  if (pad === "/telefoon/video" && (request.method === "GET" || request.method === "HEAD")) return video(request, env, url);
  const g = await sessieGebruiker(request, env);
  if (!g) return json3({ error: "niet_ingelogd", error_description: "Log eerst in met je Kliplab-account." }, 401);
  if (pad === "/telefoon/clip" && request.method === "PUT") return clipOpslaan(request, env, g, url);
  if (pad === "/telefoon/clips" && request.method === "GET") return clipsLijst(env, g, url);
  if (pad === "/telefoon/opdrachten" && request.method === "GET") return opdrachten(env, g);
  if (request.method !== "POST") return json3({ error: "not_found" }, 404);
  const body = await leesJson2(request);
  switch (pad) {
    case "/telefoon/keuze":
      return keuze(env, g, body);
    case "/telefoon/klaar":
      return klaar(env, g, body);
    case "/telefoon/weg":
      return weg(env, g, body);
    default:
      return json3({ error: "not_found" }, 404);
  }
}
async function clipOpslaan(request, env, g, url) {
  if (!env.CLIPS) return opslagFout();
  const naam = normNaam(url.searchParams.get("naam"));
  if (!naam) return fout2("invalid_request", "naam klopt niet.");
  const lengte = Number(request.headers.get("content-length") || 0);
  if (lengte > MAX_VIDEO) return fout2("te_groot", "De voorvertoning is te groot.", 413);
  let info = {};
  try {
    info = JSON.parse(new TextDecoder().decode(unb64url(request.headers.get("x-kliplab-info") || ""))) || {};
  } catch {
    info = {};
  }
  info = schoonInfo(info);
  const bestaand = await env.DB.prepare("SELECT versie FROM telefoon_clips WHERE user_id = ? AND naam = ?").bind(g.id, naam).first();
  if (!bestaand) {
    const n = await env.DB.prepare("SELECT COUNT(*) AS n FROM telefoon_clips WHERE user_id = ?").bind(g.id).first();
    if (n && Number(n.n) >= MAX_CLIPS) return fout2("te_veel", `Er staan al ${MAX_CLIPS} clips klaar om te keuren. Keur eerst een paar clips.`, 409);
  }
  const data = new Uint8Array(await request.arrayBuffer());
  if (!data.length) return fout2("invalid_request", "Er zat geen video bij.");
  if (data.length > MAX_VIDEO) return fout2("te_groot", "De voorvertoning is te groot.", 413);
  if (!isMp4(data)) return fout2("invalid_request", "Dit is geen mp4-video.");
  const versie = (bestaand ? Number(bestaand.versie) : 0) + 1;
  await env.CLIPS.put(await videoSleutel(g.id, naam), data, { httpMetadata: { contentType: "video/mp4" } });
  const t = Date.now();
  if (bestaand) {
    await env.DB.prepare("UPDATE telefoon_clips SET titel = ?, info = ?, versie = ?, status = 'keuren', opdracht = NULL, duim = '', grootte = ?, bijgewerkt = ? WHERE user_id = ? AND naam = ?").bind(info.titel || "", JSON.stringify(info), versie, data.length, t, g.id, naam).run();
  } else {
    await env.DB.prepare("INSERT INTO telefoon_clips (user_id, naam, titel, info, versie, status, opdracht, nr, duim, grootte, gemaakt, bijgewerkt) VALUES (?, ?, ?, ?, ?, 'keuren', NULL, 0, '', ?, ?, ?)").bind(g.id, naam, info.titel || "", JSON.stringify(info), versie, data.length, t, t).run();
  }
  return json3({ ok: true, versie });
}
async function opdrachten(env, g) {
  const r = await env.DB.prepare("SELECT naam, opdracht, nr, duim FROM telefoon_clips WHERE user_id = ? AND opdracht IS NOT NULL ORDER BY bijgewerkt").bind(g.id).all();
  return json3({ opdrachten: (r.results || []).map((x) => ({ naam: x.naam, opdracht: x.opdracht, nr: Number(x.nr), duim: x.duim || "" })) });
}
async function klaar(env, g, b) {
  const naam = normNaam(b.naam);
  const nr = Number(b.nr);
  if (!naam || !Number.isInteger(nr)) return fout2("invalid_request", "naam en nr zijn nodig.");
  const status2 = ["keuren", "goed", "afgekeurd", "bezig", "gepost"].includes(b.status) ? b.status : null;
  if (status2) {
    await env.DB.prepare("UPDATE telefoon_clips SET opdracht = NULL, status = ?, bijgewerkt = ? WHERE user_id = ? AND naam = ? AND nr = ?").bind(status2, Date.now(), g.id, naam, nr).run();
  } else {
    await env.DB.prepare("UPDATE telefoon_clips SET opdracht = NULL WHERE user_id = ? AND naam = ? AND nr = ?").bind(g.id, naam, nr).run();
  }
  return json3({ ok: true });
}
async function weg(env, g, b) {
  const namen = Array.isArray(b.namen) ? b.namen.map(normNaam).filter(Boolean).slice(0, 200) : [];
  let n = 0;
  for (const naam of namen) {
    const r = await env.DB.prepare("DELETE FROM telefoon_clips WHERE user_id = ? AND naam = ?").bind(g.id, naam).run();
    if (env.CLIPS) {
      try {
        await env.CLIPS.delete(await videoSleutel(g.id, naam));
      } catch {
      }
    }
    n += Number(r?.meta?.changes || 0);
  }
  return json3({ ok: true, weg: n });
}
async function clipsLijst(env, g, url) {
  const r = await env.DB.prepare("SELECT naam, titel, info, versie, status, opdracht, duim, bijgewerkt FROM telefoon_clips WHERE user_id = ? ORDER BY gemaakt DESC").bind(g.id).all();
  const tot = Date.now() + VIDEO_UREN * 3600 * 1e3;
  const clips = [];
  for (const x of r.results || []) {
    let info = {};
    try {
      info = JSON.parse(x.info || "{}");
    } catch {
      info = {};
    }
    const sig = await onderteken(env, `${g.id}|${x.naam}|${x.versie}|${tot}`);
    const q = new URLSearchParams({ u: String(g.id), n: x.naam, v: String(x.versie), tot: String(tot), sig });
    clips.push({
      naam: x.naam,
      titel: x.titel,
      info,
      versie: Number(x.versie),
      status: x.status,
      opdracht: x.opdracht || "",
      duim: x.duim || "",
      bijgewerkt: Number(x.bijgewerkt),
      video: env.CLIPS && sig ? `${url.origin}/telefoon/video?${q}` : ""
    });
  }
  return json3({ clips, opslag: !!env.CLIPS, email: g.email });
}
async function keuze(env, g, b) {
  const naam = normNaam(b.naam);
  const k = String(b.keuze || "");
  if (!naam || !KEUZES.has(k)) return fout2("invalid_request", "naam of keuze klopt niet.");
  const duim = b.duim === void 0 ? null : String(b.duim);
  if (duim !== null && !DUIMEN.has(duim)) return fout2("invalid_request", "duim klopt niet.");
  const rij = await env.DB.prepare("SELECT status, duim FROM telefoon_clips WHERE user_id = ? AND naam = ?").bind(g.id, naam).first();
  if (!rij) return fout2("niet_gevonden", "Deze clip staat niet meer klaar (al gepost of weggehaald).", 404);
  if (rij.status === "gepost") return fout2("al_gepost", "Deze clip is al gepost.", 409);
  const status2 = { goed: "goed", afkeuren: "afgekeurd", terug: "keuren" }[k] || "bezig";
  const d = duim === null ? rij.duim || "" : duim;
  await env.DB.prepare("UPDATE telefoon_clips SET status = ?, opdracht = ?, nr = nr + 1, duim = ?, bijgewerkt = ? WHERE user_id = ? AND naam = ?").bind(status2, k, d, Date.now(), g.id, naam).run();
  return json3({ ok: true, status: status2 });
}
async function video(request, env, url) {
  if (!env.CLIPS) return opslagFout();
  const u = Number(url.searchParams.get("u")), naam = normNaam(url.searchParams.get("n"));
  const v = Number(url.searchParams.get("v")), tot = Number(url.searchParams.get("tot"));
  const sig = url.searchParams.get("sig") || "";
  if (!Number.isInteger(u) || !naam || !Number.isInteger(v) || !tot || tot < Date.now()) return new Response("Link verlopen.", { status: 403 });
  const goed = await onderteken(env, `${u}|${naam}|${v}|${tot}`);
  if (!goed || !gelijk3(goed, sig)) return new Response("Link klopt niet.", { status: 403 });
  const sleutel = await videoSleutel(u, naam);
  const kop = await env.CLIPS.head(sleutel);
  if (!kop) return new Response("Niet gevonden.", { status: 404 });
  const grootte = Number(kop.size);
  const headers = { "content-type": "video/mp4", "accept-ranges": "bytes", "cache-control": "private, max-age=3600" };
  const bereik = leesRange(request.headers.get("range"), grootte);
  if (bereik === false) return new Response(null, { status: 416, headers: { "content-range": `bytes */${grootte}` } });
  if (request.method === "HEAD") return new Response(null, { status: 200, headers: { ...headers, "content-length": String(grootte) } });
  if (bereik) {
    const obj2 = await env.CLIPS.get(sleutel, { range: { offset: bereik.van, length: bereik.tot - bereik.van + 1 } });
    if (!obj2) return new Response("Niet gevonden.", { status: 404 });
    return new Response(obj2.body, { status: 206, headers: { ...headers, "content-length": String(bereik.tot - bereik.van + 1), "content-range": `bytes ${bereik.van}-${bereik.tot}/${grootte}` } });
  }
  const obj = await env.CLIPS.get(sleutel);
  if (!obj) return new Response("Niet gevonden.", { status: 404 });
  return new Response(obj.body, { status: 200, headers: { ...headers, "content-length": String(grootte) } });
}
function leesRange(h, grootte) {
  const m = /^bytes=(\d*)-(\d*)$/.exec(String(h || "").trim());
  if (!m || m[1] === "" && m[2] === "") return null;
  let van, tot;
  if (m[1] === "") {
    const n = Number(m[2]);
    if (!n) return false;
    van = Math.max(0, grootte - n);
    tot = grootte - 1;
  } else {
    van = Number(m[1]);
    tot = m[2] === "" ? grootte - 1 : Math.min(Number(m[2]), grootte - 1);
  }
  if (van >= grootte || tot < van) return false;
  return { van, tot };
}
function normNaam(n) {
  const s = String(n ?? "").trim();
  return s.length >= 1 && s.length <= 160 && /^[\p{L}\p{N} ._()\-]+$/u.test(s) ? s : "";
}
function schoonInfo(i) {
  const tekst2 = (v, max) => String(v ?? "").slice(0, max);
  const getal = (v) => Number.isFinite(Number(v)) && v !== "" && v !== null ? Number(v) : null;
  return {
    titel: tekst2(i.titel, 200),
    tekst: tekst2(i.tekst, 2200),
    game: tekst2(i.game, 80),
    stijl: tekst2(i.stijl, 30),
    hook: tekst2(i.hook, 200),
    hooksoort: tekst2(i.hooksoort, 30),
    score: getal(i.score),
    label: tekst2(i.label, 40),
    duur: getal(i.duur),
    pro: !!i.pro,
    rustig: !!i.rustig,
    ronde: getal(i.ronde) || 0,
    edits: Array.isArray(i.edits) ? i.edits.slice(0, 30).map((e) => tekst2(e, 40)) : []
  };
}
function isMp4(d) {
  return d.length > 12 && d[4] === 102 && d[5] === 116 && d[6] === 121 && d[7] === 112;
}
async function videoSleutel(uid, naam) {
  return `telefoon/${uid}/${await sha256Hex2(naam)}.mp4`;
}
async function onderteken(env, tekst2) {
  const raw = sleutelBytes(env.ACCOUNT_SLEUTEL);
  if (!raw) return "";
  const basis = await crypto.subtle.importKey("raw", raw, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const afgeleid = new Uint8Array(await crypto.subtle.sign("HMAC", basis, enc2.encode("kliplab-telefoon-video")));
  const k = await crypto.subtle.importKey("raw", afgeleid, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return b64url2(new Uint8Array(await crypto.subtle.sign("HMAC", k, enc2.encode(tekst2))));
}
function gelijk3(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}
async function sha256Hex2(s) {
  const h = new Uint8Array(await crypto.subtle.digest("SHA-256", enc2.encode(String(s))));
  return Array.from(h, (x) => x.toString(16).padStart(2, "0")).join("");
}
function b64url2(u) {
  let s = "";
  for (const x of u) s += String.fromCharCode(x);
  return btoa(s).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");
}
function unb64url(s) {
  s = String(s).replace(/-/g, "+").replace(/_/g, "/");
  while (s.length % 4) s += "=";
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
}
async function leesJson2(request) {
  try {
    return await request.json() || {};
  } catch {
    return {};
  }
}
function opslagFout() {
  return json3({ error: "opslag_niet_ingesteld", error_description: "De opslag voor video's (R2-bucket met binding CLIPS) staat nog niet aan op de Kliplab-server." }, 503);
}
function fout2(error, beschrijving, status2 = 400) {
  return json3({ error, error_description: beschrijving }, status2);
}
function json3(obj, status2 = 200) {
  return new Response(JSON.stringify(obj), { status: status2, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });
}

// src/telefoon-iconen.js
var icoon192 = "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";
var icoon512 = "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";
var apple180 = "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";

// src/telefoon-app.js
var APP_VERSIE = "1";
function telefoonApp(request, pad) {
  const url = new URL(request.url);
  if (request.method !== "GET" && request.method !== "HEAD") return new Response("Niet gevonden.", { status: 404 });
  switch (pad) {
    case "/app":
      return tekst(APP_HTML, "text/html; charset=utf-8", "no-cache");
    case "/app/manifest.webmanifest":
      return tekst(JSON.stringify(manifest()), "application/manifest+json; charset=utf-8", "no-cache");
    case "/app/sw.js": {
      const r = tekst(SW_JS, "text/javascript; charset=utf-8", "no-cache");
      r.headers.set("service-worker-allowed", "/app");
      return r;
    }
    case "/app/icoon-192.png":
      return png(icoon192);
    case "/app/icoon-512.png":
      return png(icoon512);
    case "/app/apple-touch-icon.png":
      return png(apple180);
    case "/app/qr": {
      const link = `${url.origin}/app`;
      const qr = encode(link, { ecc: "M", border: 0 }).data.map((rij) => rij.map((x) => x ? "1" : "0").join(""));
      return new Response(JSON.stringify({ url: link, qr }), { headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });
    }
    default:
      return new Response("Niet gevonden.", { status: 404 });
  }
}
function manifest() {
  return {
    name: "Kliplab",
    short_name: "Kliplab",
    description: "Keur je clips voordat Kliplab ze post.",
    id: "/app",
    start_url: "/app",
    scope: "/app",
    display: "standalone",
    orientation: "portrait",
    background_color: "#05060C",
    theme_color: "#05060C",
    lang: "nl",
    icons: [
      { src: "/app/icoon-192.png", sizes: "192x192", type: "image/png", purpose: "any" },
      { src: "/app/icoon-512.png", sizes: "512x512", type: "image/png", purpose: "any maskable" }
    ]
  };
}
function tekst(s, type, cache) {
  return new Response(s, { headers: { "content-type": type, "cache-control": cache, "x-content-type-options": "nosniff", "referrer-policy": "no-referrer" } });
}
function png(b642) {
  const bytes = Uint8Array.from(atob(b642), (c) => c.charCodeAt(0));
  return new Response(bytes, { headers: { "content-type": "image/png", "cache-control": "public, max-age=86400" } });
}
var SW_JS = `const KAST = 'kliplab-app-${APP_VERSIE}';
const SCHIL = ['/app', '/app/manifest.webmanifest', '/app/icoon-192.png', '/app/apple-touch-icon.png'];
self.addEventListener('install', (e) => { e.waitUntil(caches.open(KAST).then((c) => c.addAll(SCHIL)).then(() => self.skipWaiting())); });
self.addEventListener('activate', (e) => { e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== KAST).map((k) => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', (e) => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin || !SCHIL.includes(u.pathname)) return;
  e.respondWith(fetch(e.request).then((r) => { const kopie = r.clone(); caches.open(KAST).then((c) => c.put(e.request, kopie)); return r; }).catch(() => caches.match(e.request)));
});
`;
var APP_HTML = `<!DOCTYPE html>
<html lang="nl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#05060C">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="Kliplab">
<meta name="referrer" content="no-referrer">
<title>Kliplab</title>
<link rel="manifest" href="/app/manifest.webmanifest">
<link rel="icon" type="image/png" href="/app/icoon-192.png">
<link rel="apple-touch-icon" href="/app/apple-touch-icon.png">
<style>
:root{--achter:#05060C;--zij:#0B0D16;--kaart:#11131E;--kaart2:#1A1D2B;--rand:#2A2F45;--tekst:#F1F3FA;--zacht:#B4BAD4;--accent:#C8F560;--cyaan:#38E1F0;--rood:#FF8A7A;--paars:#A78BFA}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{margin:0;background:var(--achter);color:var(--tekst);font:16px/1.45 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
body{min-height:100vh;padding:env(safe-area-inset-top) 0 env(safe-area-inset-bottom)}
body:before{content:"";position:fixed;inset:-20% -20% auto;height:60vh;pointer-events:none;z-index:-1;
  background:radial-gradient(40% 50% at 20% 30%,rgba(76,125,255,.22),transparent 70%),radial-gradient(35% 45% at 85% 20%,rgba(255,138,61,.16),transparent 70%),radial-gradient(30% 40% at 55% 60%,rgba(200,245,96,.10),transparent 70%)}
header{position:sticky;top:0;z-index:5;display:flex;align-items:center;gap:10px;padding:12px 16px;background:rgba(5,6,12,.86);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px);border-bottom:1px solid var(--rand)}
header img{width:30px;height:30px;border-radius:8px}
header h1{font-size:19px;margin:0;font-weight:800;letter-spacing:.2px;flex:1}
main{max-width:560px;margin:0 auto;padding:14px 14px 40px}
.kaart{background:var(--kaart);border:1px solid var(--rand);border-radius:18px;padding:16px;margin:0 0 14px}
.zacht{color:var(--zacht)}
.klein{font-size:13px}
label{display:block;font-size:14px;color:var(--zacht);margin:12px 0 6px}
input{width:100%;font:inherit;font-size:17px;color:var(--tekst);background:var(--kaart2);border:1px solid var(--rand);border-radius:12px;padding:13px 14px;outline:none}
input:focus{border-color:var(--accent)}
button{font:inherit;font-weight:700;border:1px solid var(--rand);border-radius:14px;background:var(--kaart2);color:var(--tekst);padding:12px 14px;min-height:48px;cursor:pointer}
button:active{background:#242838}
button:disabled{opacity:.5}
.hoofd{background:var(--accent);color:#0B0D16;border-color:var(--accent)}
.hoofd:active{background:#D7FA86}
.gevaar{color:var(--rood);border-color:#5A2A26}
.breed{width:100%;margin-top:16px}
.tekstknop{background:none;border:none;color:var(--zacht);font-weight:600;min-height:40px;padding:8px}
.melding{margin:10px 0 0;padding:10px 12px;border-radius:12px;background:#2A1614;color:var(--rood);font-size:14px;display:none}
.melding.goed{background:#16210F;color:var(--accent)}
.tabs{display:grid;grid-template-columns:repeat(4,1fr);gap:6px;margin:0 0 14px}
.tabs button{min-height:44px;padding:6px 4px;border-radius:12px;font-size:13px;line-height:1.15}
.tabs button b{display:block;font-size:17px}
.tabs button.aan{background:var(--tekst);color:var(--achter);border-color:var(--tekst)}
.clip{padding:0;overflow:hidden}
.clip video{display:block;width:100%;max-height:58vh;aspect-ratio:9/16;object-fit:contain;background:#000}
.clip .geen-video{aspect-ratio:9/16;max-height:40vh;display:flex;align-items:center;justify-content:center;background:#000;color:var(--zacht);padding:20px;text-align:center;font-size:14px}
.clip .binnen{padding:14px 14px 16px}
.clip h2{font-size:17px;margin:0 0 6px;line-height:1.3;word-wrap:break-word}
.chips{display:flex;flex-wrap:wrap;gap:6px;margin:0 0 12px}
.chip{font-size:12px;padding:3px 9px;border-radius:999px;background:var(--kaart2);border:1px solid var(--rand);color:var(--zacht)}
.chip.groen{color:var(--accent);border-color:#3B4A1E}
.chip.paars{color:var(--paars);border-color:#3C3463}
.chip.rood{color:var(--rood);border-color:#5A2A26}
.rij{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.rij3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px;margin-top:8px}
.rij3 button{font-size:13px;padding:10px 6px;line-height:1.2}
.duimen{display:flex;gap:8px;margin-top:8px}
.duimen button{flex:1;min-height:44px;font-size:20px}
.duimen button.aan{border-color:var(--accent);background:#1C2412}
.status{margin:0 0 10px;padding:10px 12px;border-radius:12px;background:var(--kaart2);font-size:14px;color:var(--zacht)}
.status.goed{color:var(--accent);background:#16210F}
.status.af{color:var(--rood);background:#2A1614}
.leeg{text-align:center;padding:30px 16px}
.leeg b{display:block;font-size:18px;margin-bottom:6px}
details{margin-top:10px}
summary{color:var(--zacht);font-size:14px;cursor:pointer}
pre{white-space:pre-wrap;font:13px/1.45 inherit;color:var(--zacht);margin:8px 0 0}
.verborgen{display:none!important}
.uitleg{padding:12px 14px;font-size:14px}
.uitleg ol{margin:6px 0 0;padding-left:20px;color:var(--zacht)}
.uitleg li{margin:2px 0}
.uitleg .tekstknop{min-height:36px;padding:4px;margin-top:4px;font-size:13px}
</style>
</head>
<body>
<header><img src="/app/icoon-192.png" alt=""><h1>Kliplab</h1><button id="vernieuw" class="tekstknop verborgen" type="button">Vernieuwen</button><button id="uit" class="tekstknop verborgen" type="button">Uitloggen</button></header>
<main>
  <section id="login" class="verborgen">
    <div class="kaart">
      <h2 style="margin:0 0 4px;font-size:22px">Inloggen</h2>
      <p class="zacht klein" style="margin:0">Met je Kliplab-account, net als op je pc.</p>
      <form id="fWachtwoord">
        <label for="email">E-mailadres</label><input id="email" type="email" autocomplete="username" inputmode="email" required>
        <label for="ww">Wachtwoord</label><input id="ww" type="password" autocomplete="current-password" required>
        <button class="hoofd breed" type="submit">Verder</button>
      </form>
      <form id="fCode" class="verborgen">
        <label for="code">Code uit je authenticator-app</label><input id="code" inputmode="numeric" autocomplete="one-time-code" maxlength="20" required>
        <p class="zacht klein" style="margin:6px 0 0">Geen toegang tot de app? Vul een van je herstelcodes in.</p>
        <button class="hoofd breed" type="submit">Inloggen</button>
        <button id="terugLogin" class="tekstknop breed" type="button">Terug</button>
      </form>
      <p id="loginFout" class="melding"></p>
    </div>
  </section>
  <section id="clips" class="verborgen">
    <div id="installeer" class="kaart uitleg verborgen">
      <b>Zet Kliplab op je beginscherm</b>
      <ol id="installeerStappen"></ol>
      <button id="installeerKnop" class="hoofd breed verborgen" type="button">Op beginscherm zetten</button>
      <button id="installeerWeg" class="tekstknop breed" type="button">Niet meer tonen</button>
    </div>
    <div class="tabs" id="tabs"></div>
    <p id="clipsFout" class="melding"></p>
    <div id="lijst"></div>
  </section>
</main>
<script>
'use strict';
const $ = (id) => document.getElementById(id);
const opslag = { get: (k) => { try { return localStorage.getItem(k) || ''; } catch { return ''; } }, set: (k, v) => { try { v ? localStorage.setItem(k, v) : localStorage.removeItem(k); } catch {} } };
let sessie = opslag.get('kliplab_sessie');
let loginToken = '';
let alle = [];
let tab = 'keuren';
let bezigMet = new Set();

const TABS = [['keuren', 'Keuren'], ['bezig', 'In de maak'], ['goed', 'Goed'], ['afgekeurd', 'Afgekeurd']];
const STIJL = { reactie: 'Reactie', chaos: 'Chaos', filmisch: 'Filmisch', klassiek: 'Klassiek' };
const OPDRACHT = { hook: 'Andere hook', rustig: 'Minder effecten', opnieuw: 'Opnieuw maken', goed: 'Goedgekeurd', afkeuren: 'Afgekeurd', terug: 'Terug naar keuren' };

async function api(methode, pad, body) {
  const h = {};
  if (sessie) h.authorization = 'Bearer ' + sessie;
  if (body) h['content-type'] = 'application/json';
  let r;
  try { r = await fetch(pad, { method: methode, headers: h, body: body ? JSON.stringify(body) : undefined, cache: 'no-store' }); }
  catch { return { ok: false, status: 0, data: { error_description: 'Geen verbinding met Kliplab. Heb je internet?' } }; }
  let data = {};
  try { data = await r.json(); } catch {}
  if (r.status === 401 && pad.startsWith('/telefoon/')) { uitloggen(false); }
  return { ok: r.ok, status: r.status, data };
}
function melding(el, tekst, goed) { el.textContent = tekst || ''; el.style.display = tekst ? 'block' : 'none'; el.classList.toggle('goed', !!goed); }
function toon(scherm) {
  $('login').classList.toggle('verborgen', scherm !== 'login');
  $('clips').classList.toggle('verborgen', scherm !== 'clips');
  $('uit').classList.toggle('verborgen', scherm !== 'clips');
  $('vernieuw').classList.toggle('verborgen', scherm !== 'clips');
}

// ---------- inloggen
$('fWachtwoord').addEventListener('submit', async (e) => {
  e.preventDefault(); melding($('loginFout'), '');
  const knop = e.submitter || e.target.querySelector('button'); knop.disabled = true;
  const r = await api('POST', '/account/login', { email: $('email').value.trim(), wachtwoord: $('ww').value });
  knop.disabled = false;
  if (!r.ok) { melding($('loginFout'), r.data.error_description || 'Inloggen lukte niet.'); return; }
  loginToken = r.data.login_token;
  $('fWachtwoord').classList.add('verborgen'); $('fCode').classList.remove('verborgen'); $('code').value = ''; $('code').focus();
});
$('fCode').addEventListener('submit', async (e) => {
  e.preventDefault(); melding($('loginFout'), '');
  const knop = e.submitter || e.target.querySelector('button'); knop.disabled = true;
  const c = $('code').value.replace(/\\s+/g, '');
  const body = /^\\d{6}$/.test(c) ? { login_token: loginToken, code: c } : { login_token: loginToken, herstelcode: c };
  const r = await api('POST', '/account/login/code', body);
  knop.disabled = false;
  if (!r.ok) { melding($('loginFout'), r.data.error_description || 'Die code klopt niet.'); return; }
  sessie = r.data.sessie; opslag.set('kliplab_sessie', sessie); $('ww').value = '';
  opslag.set('kliplab_email', $('email').value.trim());
  start();
});
$('terugLogin').addEventListener('click', () => { $('fCode').classList.add('verborgen'); $('fWachtwoord').classList.remove('verborgen'); melding($('loginFout'), ''); });
async function uitloggen(vraag) {
  if (vraag && !confirm('Uitloggen op deze telefoon?')) return;
  if (vraag && sessie) await api('POST', '/account/uitloggen', {});
  sessie = ''; opslag.set('kliplab_sessie', '');
  $('fCode').classList.add('verborgen'); $('fWachtwoord').classList.remove('verborgen');
  $('email').value = opslag.get('kliplab_email');
  toon('login');
}
$('uit').addEventListener('click', () => uitloggen(true));
$('vernieuw').addEventListener('click', () => laad(true));

// ---------- clips
async function laad(knop) {
  if (!sessie) return;
  if (knop) { $('vernieuw').disabled = true; $('vernieuw').textContent = 'Bezig...'; }
  const r = await api('GET', '/telefoon/clips');
  if (knop) { $('vernieuw').disabled = false; $('vernieuw').textContent = 'Vernieuwen'; }
  if (!sessie) return;
  if (!r.ok) { melding($('clipsFout'), r.data.error_description || 'Clips ophalen lukte niet.'); return; }
  melding($('clipsFout'), r.data.opslag ? '' : 'De opslag voor video\\'s staat nog niet aan op de Kliplab-server. Je ziet de clips zodra die aan staat.');
  alle = r.data.clips || [];
  teken();
}
function aantal(t) { return alle.filter((c) => c.status === t).length; }
function teken() {
  const tabs = $('tabs'); tabs.textContent = '';
  for (const [k, naam] of TABS) {
    const b = document.createElement('button'); b.type = 'button';
    const tal = document.createElement('b'); tal.textContent = aantal(k); b.append(tal, naam);
    b.className = k === tab ? 'aan' : '';
    b.addEventListener('click', () => { tab = k; teken(); window.scrollTo(0, 0); });
    tabs.appendChild(b);
  }
  // Video's die al in beeld staan laten staan (anders stopt een clip die je net afspeelt).
  const lijst = $('lijst');
  const zicht = alle.filter((c) => c.status === tab);
  const oud = new Map([...lijst.querySelectorAll('[data-naam]')].map((el) => [el.dataset.naam + '|' + el.dataset.versie + '|' + el.dataset.status, el]));
  lijst.textContent = '';
  if (!zicht.length) {
    const d = document.createElement('div'); d.className = 'kaart leeg';
    const b = document.createElement('b');
    const p = document.createElement('p'); p.className = 'zacht klein'; p.style.margin = '0';
    if (tab === 'keuren') { b.textContent = 'Niets te keuren'; p.textContent = alle.length ? 'Alle clips zijn gekeurd. Nieuwe clips verschijnen hier vanzelf zodra Kliplab ze heeft gemaakt.' : 'Nog geen clips. Staat Clips keuren op je telefoon aan in Kliplab op je pc (Instellingen > Koppelingen)? Dan verschijnen nieuwe clips hier vanzelf.'; }
    else if (tab === 'bezig') { b.textContent = 'Niets in de maak'; p.textContent = 'Kies bij een clip Hook wisselen, Effecten minder of Opnieuw maken: dan maakt je pc een nieuwe versie.'; }
    else { b.textContent = 'Nog niets hier'; p.textContent = ''; }
    d.append(b, p); lijst.appendChild(d); return;
  }
  for (const c of zicht) {
    const k = c.naam + '|' + c.versie + '|' + c.status;
    lijst.appendChild(oud.get(k) && !bezigMet.has(c.naam) ? oud.get(k) : kaart(c));
  }
}
function chip(tekst, soort) { const s = document.createElement('span'); s.className = 'chip' + (soort ? ' ' + soort : ''); s.textContent = tekst; return s; }
function knop(tekst, klasse, fn) { const b = document.createElement('button'); b.type = 'button'; b.textContent = tekst; if (klasse) b.className = klasse; b.addEventListener('click', fn); return b; }
function kaart(c) {
  const d = document.createElement('article');
  d.className = 'kaart clip'; d.dataset.naam = c.naam; d.dataset.versie = c.versie; d.dataset.status = c.status;
  if (c.video) {
    const v = document.createElement('video');
    v.controls = true; v.playsInline = true; v.setAttribute('playsinline', ''); v.preload = 'metadata'; v.src = c.video + '#t=0.1';
    d.appendChild(v);
  } else {
    const g = document.createElement('div'); g.className = 'geen-video'; g.textContent = 'Geen video (opslag staat nog niet aan).'; d.appendChild(g);
  }
  const b = document.createElement('div'); b.className = 'binnen';
  const i = c.info || {};
  const h = document.createElement('h2'); h.textContent = c.titel || c.naam; b.appendChild(h);
  const chips = document.createElement('div'); chips.className = 'chips';
  if (i.stijl) chips.appendChild(chip('Stijl ' + (STIJL[i.stijl] || i.stijl), 'paars'));
  if (i.score !== null && i.score !== undefined) chips.appendChild(chip('Viraal-score ' + i.score, 'groen'));
  if (i.duur) chips.appendChild(chip(Math.round(i.duur) + ' s'));
  if (i.game) chips.appendChild(chip(i.game));
  if (i.rustig) chips.appendChild(chip('Minder effecten'));
  if (i.ronde) chips.appendChild(chip('Versie ' + (i.ronde + 1)));
  if (c.versie > 1 && !i.ronde) chips.appendChild(chip('Versie ' + c.versie));
  b.appendChild(chips);
  if (i.hook) { const p = document.createElement('p'); p.className = 'klein zacht'; p.style.margin = '0 0 12px'; p.textContent = 'Hook: ' + i.hook; b.appendChild(p); }

  if (c.status === 'bezig') {
    const s = document.createElement('div'); s.className = 'status';
    s.textContent = (OPDRACHT[c.opdracht] || 'Nieuwe versie') + ': je pc maakt een nieuwe versie. Die verschijnt vanzelf bij Keuren (staat je pc uit, dan gebeurt het zodra hij aan gaat).';
    b.appendChild(s);
  } else if (c.status === 'goed') {
    const s = document.createElement('div'); s.className = 'status goed'; s.textContent = 'Goedgekeurd. Kliplab post deze clip op de volgende posttijd.'; b.appendChild(s);
    b.appendChild(knop('Toch weer keuren', 'breed', () => kies(c, 'terug')));
  } else if (c.status === 'afgekeurd') {
    const s = document.createElement('div'); s.className = 'status af'; s.textContent = 'Afgekeurd. Deze clip wordt niet gepost.'; b.appendChild(s);
    b.appendChild(knop('Toch weer keuren', 'breed', () => kies(c, 'terug')));
  } else {
    const rij = document.createElement('div'); rij.className = 'rij';
    rij.append(knop('Goed, posten', 'hoofd', () => kies(c, 'goed')), knop('Afkeuren', 'gevaar', () => kies(c, 'afkeuren')));
    b.appendChild(rij);
    const rij3 = document.createElement('div'); rij3.className = 'rij3';
    rij3.append(knop('Hook wisselen', '', () => kies(c, 'hook')), knop('Effecten minder', '', () => kies(c, 'rustig')), knop('Opnieuw maken', '', () => kies(c, 'opnieuw')));
    b.appendChild(rij3);
  }
  if (c.status !== 'bezig') {
    const du = document.createElement('div'); du.className = 'duimen';
    const op = knop('\\u{1F44D}', c.duim === 'op' ? 'aan' : '', () => duim(c, c.duim === 'op' ? '' : 'op'));
    const neer = knop('\\u{1F44E}', c.duim === 'neer' ? 'aan' : '', () => duim(c, c.duim === 'neer' ? '' : 'neer'));
    op.setAttribute('aria-label', 'Duim omhoog'); neer.setAttribute('aria-label', 'Duim omlaag');
    du.append(op, neer); b.appendChild(du);
  }
  if (i.tekst) {
    const det = document.createElement('details'); const s = document.createElement('summary'); s.textContent = 'Tekst bij de post';
    const pre = document.createElement('pre'); pre.textContent = i.tekst; det.append(s, pre); b.appendChild(det);
  }
  d.appendChild(b);
  return d;
}
async function kies(c, keuze) {
  bezigMet.add(c.naam);
  for (const el of document.querySelectorAll('[data-naam] button')) if (el.closest('[data-naam]').dataset.naam === c.naam) el.disabled = true;
  const r = await api('POST', '/telefoon/keuze', { naam: c.naam, keuze });
  bezigMet.delete(c.naam);
  if (!r.ok) { melding($('clipsFout'), r.data.error_description || 'Dat lukte niet. Probeer het nog eens.'); await laad(); return; }
  melding($('clipsFout'), '');
  c.status = r.data.status; c.opdracht = keuze;
  teken();
}
async function duim(c, d) {
  const r = await api('POST', '/telefoon/keuze', { naam: c.naam, keuze: c.status === 'goed' ? 'goed' : c.status === 'afgekeurd' ? 'afkeuren' : 'terug', duim: d });
  if (!r.ok) { melding($('clipsFout'), r.data.error_description || 'Dat lukte niet.'); return; }
  c.duim = d; c.status = r.data.status; bezigMet.add(c.naam); teken(); bezigMet.delete(c.naam);
}

// ---------- op het beginscherm zetten
let installPrompt = null;
window.addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); installPrompt = e; installUitleg(); });
function installUitleg() {
  const los = matchMedia('(display-mode: standalone)').matches || navigator.standalone;
  if (los || opslag.get('kliplab_installeer_weg')) { $('installeer').classList.add('verborgen'); return; }
  const ios = /iphone|ipad|ipod/i.test(navigator.userAgent);
  const ol = $('installeerStappen'); ol.textContent = '';
  const stappen = ios
    ? ['Open deze pagina in Safari.', 'Tik onderin op Deel (het vierkantje met de pijl omhoog).', 'Kies Zet op beginscherm en tik op Voeg toe.']
    : installPrompt ? ['Tik op de knop hieronder.'] : ['Tik in Chrome rechtsboven op de drie puntjes.', 'Kies App installeren of Toevoegen aan startscherm.'];
  for (const s of stappen) { const li = document.createElement('li'); li.textContent = s; ol.appendChild(li); }
  $('installeerKnop').classList.toggle('verborgen', !installPrompt);
  $('installeer').classList.remove('verborgen');
}
$('installeerKnop').addEventListener('click', async () => { if (!installPrompt) return; installPrompt.prompt(); try { await installPrompt.userChoice; } catch {} installPrompt = null; installUitleg(); });
$('installeerWeg').addEventListener('click', () => { opslag.set('kliplab_installeer_weg', '1'); $('installeer').classList.add('verborgen'); });

// ---------- start
function start() {
  if (!sessie) { $('email').value = opslag.get('kliplab_email'); toon('login'); return; }
  toon('clips'); installUitleg(); laad();
}
// Bij terugkomen in de app (of elke halve minuut als hij open staat) nieuwe clips ophalen. Niets beweegt vanzelf:
// alleen de lijst wordt bijgewerkt, en een video die je afspeelt blijft staan.
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') laad(); });
setInterval(() => { if (document.visibilityState === 'visible' && ![...document.querySelectorAll('video')].some((v) => !v.paused)) laad(); }, 30000);
if ('serviceWorker' in navigator) navigator.serviceWorker.register('/app/sw.js', { scope: '/app' }).catch(() => {});
start();
<\/script>
</body>
</html>`;

// src/index.js
var TIKTOK_REDIRECT = "http://127.0.0.1:53682/tiktok/";
var TWITCH_REDIRECT = "http://localhost:53682/twitch/";
var GOOGLE_REDIRECT = /^http:\/\/127\.0\.0\.1:\d{2,5}\/?$/;
var index_default = {
  async fetch(request, env) {
    try {
      return await route(request, env);
    } catch (e) {
      console.error("Kliplab-server fout:", e && e.stack ? e.stack : e);
      return json4({ error: "server_error", error_description: "Er ging iets mis op de Kliplab-server." }, 500);
    }
  }
};
async function route(request, env, doFetch = fetch) {
  const url = new URL(request.url);
  const p = url.pathname.replace(/\/+$/, "") || "/";
  if (p === "/account" || p.startsWith("/account/")) return account(request, env, p);
  if (p === "/abonnement" || p.startsWith("/abonnement/")) return abonnement(request, env, p);
  if (p.startsWith("/telefoon/")) return telefoon(request, env, p);
  if (p === "/app" || p.startsWith("/app/")) return telefoonApp(request, p);
  if (request.method === "GET" && p === "/") return new Response("Kliplab-server", { headers: { "content-type": "text/plain; charset=utf-8" } });
  if (request.method === "GET" && p === "/config") return json4(publicConfig(env));
  if (request.method === "GET" && p === "/terug/instagram") return instagramTerug(url);
  if (request.method === "GET" && p === "/twitch/game") return twitchGame(url, env, doFetch);
  if (request.method !== "POST") return json4({ error: "not_found" }, 404);
  const body = await readBody(request);
  switch (p) {
    case "/google/token":
      if (!GOOGLE_REDIRECT.test(body.redirect_uri || "")) return fout3("invalid_request", "redirect_uri hoort 127.0.0.1 te zijn.");
      if (!body.code || !body.code_verifier) return fout3("invalid_request", "code en code_verifier zijn nodig.");
      return proxyForm(doFetch, "https://oauth2.googleapis.com/token", {
        client_id: env.GOOGLE_CLIENT_ID,
        client_secret: env.GOOGLE_CLIENT_SECRET,
        grant_type: "authorization_code",
        code: body.code,
        code_verifier: body.code_verifier,
        redirect_uri: body.redirect_uri
      });
    case "/google/refresh":
      if (!body.refresh_token) return fout3("invalid_request", "refresh_token is nodig.");
      return proxyForm(doFetch, "https://oauth2.googleapis.com/token", {
        client_id: env.GOOGLE_CLIENT_ID,
        client_secret: env.GOOGLE_CLIENT_SECRET,
        grant_type: "refresh_token",
        refresh_token: body.refresh_token
      });
    case "/tiktok/token":
      if (body.redirect_uri !== TIKTOK_REDIRECT) return fout3("invalid_request", "redirect_uri klopt niet.");
      if (!body.code || !body.code_verifier) return fout3("invalid_request", "code en code_verifier zijn nodig.");
      return proxyForm(doFetch, "https://open.tiktokapis.com/v2/oauth/token/", {
        client_key: env.TIKTOK_CLIENT_KEY,
        client_secret: env.TIKTOK_CLIENT_SECRET,
        grant_type: "authorization_code",
        code: body.code,
        code_verifier: body.code_verifier,
        redirect_uri: TIKTOK_REDIRECT
      });
    case "/tiktok/refresh":
      if (!body.refresh_token) return fout3("invalid_request", "refresh_token is nodig.");
      return proxyForm(doFetch, "https://open.tiktokapis.com/v2/oauth/token/", {
        client_key: env.TIKTOK_CLIENT_KEY,
        client_secret: env.TIKTOK_CLIENT_SECRET,
        grant_type: "refresh_token",
        refresh_token: body.refresh_token
      });
    case "/twitch/token":
      if (body.redirect_uri !== TWITCH_REDIRECT) return fout3("invalid_request", "redirect_uri klopt niet.");
      if (!body.code) return fout3("invalid_request", "code is nodig.");
      if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json4({ error: "niet_ingesteld", error_description: "Twitch is nog niet ingesteld op de Kliplab-server." }, 503);
      return proxyForm(doFetch, "https://id.twitch.tv/oauth2/token", {
        client_id: env.TWITCH_CLIENT_ID,
        client_secret: env.TWITCH_CLIENT_SECRET,
        grant_type: "authorization_code",
        code: body.code,
        redirect_uri: TWITCH_REDIRECT
      });
    case "/twitch/refresh":
      if (!body.refresh_token) return fout3("invalid_request", "refresh_token is nodig.");
      if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json4({ error: "niet_ingesteld", error_description: "Twitch is nog niet ingesteld op de Kliplab-server." }, 503);
      return proxyForm(doFetch, "https://id.twitch.tv/oauth2/token", {
        client_id: env.TWITCH_CLIENT_ID,
        client_secret: env.TWITCH_CLIENT_SECRET,
        grant_type: "refresh_token",
        refresh_token: body.refresh_token
      });
    case "/instagram/token":
      return instagramToken(doFetch, env, url, body);
    default:
      return json4({ error: "not_found" }, 404);
  }
}
function publicConfig(env) {
  return {
    versie: 1,
    google_client_id: env.GOOGLE_CLIENT_ID || "",
    // Meta-app-ID en de configuratie-ID van "API setup with Unified login" (Facebook Login for Business).
    instagram_app_id: env.INSTAGRAM_APP_ID || "",
    instagram_config_id: env.INSTAGRAM_CONFIG_ID || "",
    tiktok_client_key: env.TIKTOK_CLIENT_KEY || "",
    // true zodra TikTok de Direct Post-audit heeft goedgekeurd; tot dan gaat TikTok via de inbox.
    tiktok_direct_post: env.TIKTOK_DIRECT_POST === "true",
    // Twitch: alleen als ook het geheim op de server staat (anders kan koppelen niet).
    twitch_client_id: env.TWITCH_CLIENT_ID && env.TWITCH_CLIENT_SECRET ? env.TWITCH_CLIENT_ID : ""
  };
}
function instagramTerug(url) {
  const state = url.searchParams.get("state") || "";
  const poort = Number(state.split(".").pop());
  if (!Number.isInteger(poort) || poort < 1024 || poort > 65535) return new Response("Onbekende aanvraag.", { status: 400 });
  const doel = new URL(`http://127.0.0.1:${poort}/instagram/`);
  for (const k of ["code", "state", "error", "error_reason", "error_description"]) {
    let v = url.searchParams.get(k);
    if (v === null) continue;
    if (k === "code") v = v.replace(/#_$/, "");
    doel.searchParams.set(k, v);
  }
  return new Response(null, { status: 302, headers: { location: doel.toString(), "cache-control": "no-store" } });
}
var META_VERSIE = "v23.0";
async function instagramToken(doFetch, env, url, body) {
  if (!body.code) return fout3("invalid_request", "code is nodig.");
  const q = new URLSearchParams({
    client_id: env.INSTAGRAM_APP_ID,
    client_secret: env.INSTAGRAM_APP_SECRET,
    redirect_uri: `${url.origin}/terug/instagram`,
    code: String(body.code).replace(/#_$/, "")
  });
  const r = await doFetch(`https://graph.facebook.com/${META_VERSIE}/oauth/access_token?${q}`);
  const t = await r.json().catch(() => ({}));
  if (!r.ok || !t.access_token) return json4(t, r.ok ? 400 : r.status);
  return json4({ access_token: t.access_token, token_type: t.token_type || "", expires_in: t.expires_in || 0 });
}
var twitchToken = { token: "", tot: 0 };
function resetTwitchToken() {
  twitchToken = { token: "", tot: 0 };
}
async function twitchAppToken(env, doFetch, opnieuw = false) {
  if (!opnieuw && twitchToken.token && Date.now() < twitchToken.tot) return twitchToken.token;
  const r = await doFetch("https://id.twitch.tv/oauth2/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: env.TWITCH_CLIENT_ID, client_secret: env.TWITCH_CLIENT_SECRET, grant_type: "client_credentials" })
  });
  const t = await r.json().catch(() => ({}));
  if (!r.ok || !t.access_token) return "";
  twitchToken = { token: t.access_token, tot: Date.now() + Math.max(60, (t.expires_in || 3600) - 300) * 1e3 };
  return twitchToken.token;
}
async function twitchGame(url, env, doFetch) {
  const login2 = String(url.searchParams.get("login") || "").trim().toLowerCase().replace(/^[@#]/, "");
  if (!/^[a-z0-9_]{3,25}$/.test(login2)) return fout3("invalid_request", "login (Twitch-kanaalnaam) klopt niet.");
  if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json4({ error: "niet_ingesteld", error_description: "Twitch is nog niet ingesteld op de Kliplab-server." }, 503);
  for (let poging = 0; poging < 2; poging++) {
    const token = await twitchAppToken(env, doFetch, poging > 0);
    if (!token) return json4({ error: "twitch_fout", error_description: "Twitch gaf geen toegang (controleer TWITCH_CLIENT_ID en TWITCH_CLIENT_SECRET)." }, 502);
    const r = await doFetch(`https://api.twitch.tv/helix/streams?user_login=${encodeURIComponent(login2)}`, {
      headers: { "Client-Id": env.TWITCH_CLIENT_ID, Authorization: `Bearer ${token}` }
    });
    if (r.status === 401 && poging === 0) continue;
    const j = await r.json().catch(() => ({}));
    if (!r.ok) return json4({ error: "twitch_fout", error_description: `Twitch gaf code ${r.status}.` }, 502);
    const s = Array.isArray(j.data) && j.data.length ? j.data[0] : null;
    return json4({ live: !!s, game: s ? String(s.game_name || "") : "", game_id: s ? String(s.game_id || "") : "", started_at: s ? String(s.started_at || "") : "" });
  }
  return json4({ error: "twitch_fout", error_description: "Twitch gaf geen toegang." }, 502);
}
async function proxyForm(doFetch, target, fields) {
  const r = await doFetch(target, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams(fields)
  });
  const text = await r.text();
  return new Response(text, { status: r.status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });
}
async function readBody(request) {
  const type = request.headers.get("content-type") || "";
  try {
    if (type.includes("application/json")) return await request.json() || {};
    return Object.fromEntries(new URLSearchParams(await request.text()));
  } catch {
    return {};
  }
}
function fout3(error, beschrijving) {
  return json4({ error, error_description: beschrijving }, 400);
}
function json4(obj, status2 = 200) {
  return new Response(JSON.stringify(obj), { status: status2, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });
}
export {
  index_default as default,
  publicConfig,
  resetTwitchToken,
  route
};
