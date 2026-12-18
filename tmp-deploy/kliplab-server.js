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
  const tekst = `Hoi,

Je hebt gevraagd om een nieuw wachtwoord voor Kliplab. Vul deze code in Kliplab in:

    ${code}

De code werkt ${RESET_MINUTEN} minuten. Daarna heb je nog steeds de code uit je authenticator-app nodig om in te loggen.

Heb je dit niet zelf gevraagd? Dan kun je deze mail negeren: je wachtwoord blijft hetzelfde.

Kliplab`;
  const verstuurd = await stuurMail(env, email, "Je code voor een nieuw Kliplab-wachtwoord", tekst);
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
async function stuurMail(env, aan, onderwerp, tekst) {
  if (!env.RESEND_API_KEY) return false;
  try {
    const doFetch = env.__fetch || fetch;
    const r = await doFetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { authorization: "Bearer " + String(env.RESEND_API_KEY).trim(), "content-type": "application/json" },
      body: JSON.stringify({ from: env.MAIL_VAN || MAIL_VAN, to: [aan], subject: onderwerp, text: tekst })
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
function pagina(kop, tekst, status2 = 200) {
  const esc = (x) => String(x).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  const html = `<!DOCTYPE html><html lang="nl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(kop)} - Kliplab</title><style>body{margin:0;background:#07090D;color:#F2F5FA;font:16px/1.5 "Segoe UI",system-ui,sans-serif;display:grid;place-items:center;min-height:100vh}main{max-width:420px;padding:32px;background:#10141B;border:1px solid #222A37;border-radius:14px}h1{margin:0 0 8px;font-size:22px;color:#C8F560}</style></head><body><main><h1>${esc(kop)}</h1><p>${esc(tekst)}</p></main></body></html>`;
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
async function codeFout(env, tok, tekst) {
  await env.DB.prepare("UPDATE tokens SET pogingen = pogingen + 1 WHERE hash = ?").bind(tok.hash).run();
  const over = MAX_POGINGEN_TOKEN - tok.pogingen - 1;
  return fout("onjuiste_code", over > 0 ? tekst : "Te vaak een verkeerde code. Begin opnieuw.", 401);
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
async function hmacHex(geheim, tekst) {
  const enc2 = new TextEncoder();
  const k = await crypto.subtle.importKey("raw", enc2.encode(geheim), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return [...new Uint8Array(await crypto.subtle.sign("HMAC", k, enc2.encode(tekst)))].map((b) => b.toString(16).padStart(2, "0")).join("");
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

// src/index.js
var TIKTOK_REDIRECT = "http://127.0.0.1:53682/tiktok/";
var TWITCH_REDIRECT = "http://localhost:53682/twitch/";
var GOOGLE_REDIRECT = /^http:\/\/127\.0\.0\.1:\d{2,5}\/?$/;
var src_default = {
  async fetch(request, env) {
    try {
      return await route(request, env);
    } catch (e) {
      console.error("Kliplab-server fout:", e && e.stack ? e.stack : e);
      return json3({ error: "server_error", error_description: "Er ging iets mis op de Kliplab-server." }, 500);
    }
  }
};
async function route(request, env, doFetch = fetch) {
  const url = new URL(request.url);
  const p = url.pathname.replace(/\/+$/, "") || "/";
  if (p === "/account" || p.startsWith("/account/")) return account(request, env, p);
  if (p === "/abonnement" || p.startsWith("/abonnement/")) return abonnement(request, env, p);
  if (request.method === "GET" && p === "/") return new Response("Kliplab-server", { headers: { "content-type": "text/plain; charset=utf-8" } });
  if (request.method === "GET" && p === "/config") return json3(publicConfig(env));
  if (request.method === "GET" && p === "/terug/instagram") return instagramTerug(url);
  if (request.method === "GET" && p === "/twitch/game") return twitchGame(url, env, doFetch);
  if (request.method !== "POST") return json3({ error: "not_found" }, 404);
  const body = await readBody(request);
  switch (p) {
    case "/google/token":
      if (!GOOGLE_REDIRECT.test(body.redirect_uri || "")) return fout2("invalid_request", "redirect_uri hoort 127.0.0.1 te zijn.");
      if (!body.code || !body.code_verifier) return fout2("invalid_request", "code en code_verifier zijn nodig.");
      return proxyForm(doFetch, "https://oauth2.googleapis.com/token", {
        client_id: env.GOOGLE_CLIENT_ID,
        client_secret: env.GOOGLE_CLIENT_SECRET,
        grant_type: "authorization_code",
        code: body.code,
        code_verifier: body.code_verifier,
        redirect_uri: body.redirect_uri
      });
    case "/google/refresh":
      if (!body.refresh_token) return fout2("invalid_request", "refresh_token is nodig.");
      return proxyForm(doFetch, "https://oauth2.googleapis.com/token", {
        client_id: env.GOOGLE_CLIENT_ID,
        client_secret: env.GOOGLE_CLIENT_SECRET,
        grant_type: "refresh_token",
        refresh_token: body.refresh_token
      });
    case "/tiktok/token":
      if (body.redirect_uri !== TIKTOK_REDIRECT) return fout2("invalid_request", "redirect_uri klopt niet.");
      if (!body.code || !body.code_verifier) return fout2("invalid_request", "code en code_verifier zijn nodig.");
      return proxyForm(doFetch, "https://open.tiktokapis.com/v2/oauth/token/", {
        client_key: env.TIKTOK_CLIENT_KEY,
        client_secret: env.TIKTOK_CLIENT_SECRET,
        grant_type: "authorization_code",
        code: body.code,
        code_verifier: body.code_verifier,
        redirect_uri: TIKTOK_REDIRECT
      });
    case "/tiktok/refresh":
      if (!body.refresh_token) return fout2("invalid_request", "refresh_token is nodig.");
      return proxyForm(doFetch, "https://open.tiktokapis.com/v2/oauth/token/", {
        client_key: env.TIKTOK_CLIENT_KEY,
        client_secret: env.TIKTOK_CLIENT_SECRET,
        grant_type: "refresh_token",
        refresh_token: body.refresh_token
      });
    case "/twitch/token":
      if (body.redirect_uri !== TWITCH_REDIRECT) return fout2("invalid_request", "redirect_uri klopt niet.");
      if (!body.code) return fout2("invalid_request", "code is nodig.");
      if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json3({ error: "niet_ingesteld", error_description: "Twitch is nog niet ingesteld op de Kliplab-server." }, 503);
      return proxyForm(doFetch, "https://id.twitch.tv/oauth2/token", {
        client_id: env.TWITCH_CLIENT_ID,
        client_secret: env.TWITCH_CLIENT_SECRET,
        grant_type: "authorization_code",
        code: body.code,
        redirect_uri: TWITCH_REDIRECT
      });
    case "/twitch/refresh":
      if (!body.refresh_token) return fout2("invalid_request", "refresh_token is nodig.");
      if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json3({ error: "niet_ingesteld", error_description: "Twitch is nog niet ingesteld op de Kliplab-server." }, 503);
      return proxyForm(doFetch, "https://id.twitch.tv/oauth2/token", {
        client_id: env.TWITCH_CLIENT_ID,
        client_secret: env.TWITCH_CLIENT_SECRET,
        grant_type: "refresh_token",
        refresh_token: body.refresh_token
      });
    case "/instagram/token":
      return instagramToken(doFetch, env, url, body);
    default:
      return json3({ error: "not_found" }, 404);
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
  if (!body.code) return fout2("invalid_request", "code is nodig.");
  const q = new URLSearchParams({
    client_id: env.INSTAGRAM_APP_ID,
    client_secret: env.INSTAGRAM_APP_SECRET,
    redirect_uri: `${url.origin}/terug/instagram`,
    code: String(body.code).replace(/#_$/, "")
  });
  const r = await doFetch(`https://graph.facebook.com/${META_VERSIE}/oauth/access_token?${q}`);
  const t = await r.json().catch(() => ({}));
  if (!r.ok || !t.access_token) return json3(t, r.ok ? 400 : r.status);
  return json3({ access_token: t.access_token, token_type: t.token_type || "", expires_in: t.expires_in || 0 });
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
  if (!/^[a-z0-9_]{3,25}$/.test(login2)) return fout2("invalid_request", "login (Twitch-kanaalnaam) klopt niet.");
  if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json3({ error: "niet_ingesteld", error_description: "Twitch is nog niet ingesteld op de Kliplab-server." }, 503);
  for (let poging = 0; poging < 2; poging++) {
    const token = await twitchAppToken(env, doFetch, poging > 0);
    if (!token) return json3({ error: "twitch_fout", error_description: "Twitch gaf geen toegang (controleer TWITCH_CLIENT_ID en TWITCH_CLIENT_SECRET)." }, 502);
    const r = await doFetch(`https://api.twitch.tv/helix/streams?user_login=${encodeURIComponent(login2)}`, {
      headers: { "Client-Id": env.TWITCH_CLIENT_ID, Authorization: `Bearer ${token}` }
    });
    if (r.status === 401 && poging === 0) continue;
    const j = await r.json().catch(() => ({}));
    if (!r.ok) return json3({ error: "twitch_fout", error_description: `Twitch gaf code ${r.status}.` }, 502);
    const s = Array.isArray(j.data) && j.data.length ? j.data[0] : null;
    return json3({ live: !!s, game: s ? String(s.game_name || "") : "", game_id: s ? String(s.game_id || "") : "", started_at: s ? String(s.started_at || "") : "" });
  }
  return json3({ error: "twitch_fout", error_description: "Twitch gaf geen toegang." }, 502);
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
function fout2(error, beschrijving) {
  return json3({ error, error_description: beschrijving }, 400);
}
function json3(obj, status2 = 200) {
  return new Response(JSON.stringify(obj), { status: status2, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });
}
export {
  src_default as default,
  publicConfig,
  resetTwitchToken,
  route
};
