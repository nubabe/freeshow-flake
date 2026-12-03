#!/usr/bin/env node
// Replace a string inside one file of an Electron asar archive, in place.
//
// usage: node asar-replace.js <archive.asar> <path/inside/archive> <search> <replacement>
//
// Only the target file's bytes change. The header is rewritten with the new
// size/integrity of that file and shifted offsets for the files stored after
// it, so unpacked files (app.asar.unpacked) and everything else stay untouched.
// Fails unless <search> occurs exactly once in the target file.
"use strict"

const fs = require("fs")
const crypto = require("crypto")

const [archive, target, search, replacement] = process.argv.slice(2)
if (!archive || !target || search === undefined || replacement === undefined) {
    console.error("usage: asar-replace.js <archive.asar> <path/inside/archive> <search> <replacement>")
    process.exit(2)
}

const buf = fs.readFileSync(archive)

// Layout: [uint32 4][uint32 headerSize] then a pickle of the header JSON string:
// [uint32 payloadSize][uint32 jsonLength][json][padding to 4 bytes], then file data.
const headerSize = buf.readUInt32LE(4)
const jsonLength = buf.readUInt32LE(12)
const header = JSON.parse(buf.toString("utf8", 16, 16 + jsonLength))
const dataStart = 8 + headerSize

let entry = header
for (const part of target.split("/")) {
    entry = entry.files && entry.files[part]
    if (!entry) throw new Error(`${target}: not found in ${archive}`)
}
if (entry.unpacked) throw new Error(`${target}: is unpacked, patch it in app.asar.unpacked instead`)
if (entry.files || entry.link) throw new Error(`${target}: not a regular file`)

const oldOffset = Number(entry.offset)
const oldSize = entry.size
const content = buf.toString("utf8", dataStart + oldOffset, dataStart + oldOffset + oldSize)

const count = content.split(search).length - 1
if (count !== 1) throw new Error(`${target}: expected exactly 1 occurrence of the search string, found ${count}`)
const newData = Buffer.from(content.replace(search, () => replacement), "utf8")
const delta = newData.length - oldSize

// shift every packed file stored after the target
;(function shift(node) {
    for (const child of Object.values(node.files || {})) {
        if (child.files) shift(child)
        else if (child.offset !== undefined && !child.unpacked && Number(child.offset) > oldOffset) {
            child.offset = String(Number(child.offset) + delta)
        }
    }
})(header)

entry.size = newData.length
if (entry.integrity) {
    const sha256 = (b) => crypto.createHash("sha256").update(b).digest("hex")
    const blockSize = entry.integrity.blockSize || 4 * 1024 * 1024
    const blocks = []
    for (let i = 0; i < newData.length; i += blockSize) blocks.push(sha256(newData.subarray(i, i + blockSize)))
    entry.integrity = { ...entry.integrity, hash: sha256(newData), blocks }
}

const json = Buffer.from(JSON.stringify(header), "utf8")
const padding = (4 - (json.length % 4)) % 4
const headerPickle = Buffer.alloc(8 + json.length + padding)
headerPickle.writeUInt32LE(4 + json.length + padding, 0)
headerPickle.writeUInt32LE(json.length, 4)
json.copy(headerPickle, 8)
const sizePickle = Buffer.alloc(8)
sizePickle.writeUInt32LE(4, 0)
sizePickle.writeUInt32LE(headerPickle.length, 4)

const data = buf.subarray(dataStart)
fs.writeFileSync(
    archive,
    Buffer.concat([sizePickle, headerPickle, data.subarray(0, oldOffset), newData, data.subarray(oldOffset + oldSize)])
)
console.log(`patched ${target} in ${archive} (${delta >= 0 ? "+" : ""}${delta} bytes)`)
