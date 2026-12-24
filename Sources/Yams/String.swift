//
//  String+Yams.swift
//  Yams
//
//  Created by Norio Nomura on 12/7/16.
//  Copyright (c) 2016 Yams. All rights reserved.
//

internal import Foundation

extension String {
    typealias LineNumberColumnAndContents = (lineNumber: Int, column: Int, contents: String)

    func lineNumberColumnAndContents(at offset: Int) -> LineNumberColumnAndContents? {
        return index(startIndex, offsetBy: offset, limitedBy: endIndex).flatMap(lineNumberColumnAndContents)
    }

    func lineNumberColumnAndContents(at index: Index) -> LineNumberColumnAndContents {
        assert((startIndex..<endIndex).contains(index))
        var number = 0
        var outStartIndex = startIndex
        var outEndIndex = startIndex
        var outContentsEndIndex = startIndex
        unsafe getLineStart(
            &outStartIndex,
            end: &outEndIndex,
            contentsEnd: &outContentsEndIndex,
            for: startIndex..<startIndex
        )
        while outEndIndex <= index && outEndIndex < endIndex {
            number += 1
            let range: Range = outEndIndex..<outEndIndex
            unsafe getLineStart(
                &outStartIndex,
                end: &outEndIndex,
                contentsEnd: &outContentsEndIndex,
                for: range
            )
        }
        let utf16StartIndex = outStartIndex.samePosition(in: utf16).certain
        let utf16Index = index.samePosition(in: utf16).certain
        return (
            number,
            utf16.distance(from: utf16StartIndex, to: utf16Index),
            String(self[outStartIndex..<outEndIndex])
        )
    }

    func substring(at line: Int) -> String {
        var number = 0
        var outStartIndex = startIndex
        var outEndIndex = startIndex
        var outContentsEndIndex = startIndex
        unsafe getLineStart(
            &outStartIndex,
            end: &outEndIndex,
            contentsEnd: &outContentsEndIndex,
            for: startIndex..<startIndex
        )
        while number < line && outEndIndex < endIndex {
            number += 1
            let range: Range = outEndIndex..<outEndIndex
            unsafe getLineStart(
                &outStartIndex,
                end: &outEndIndex,
                contentsEnd: &outContentsEndIndex,
                for: range
            )
        }
        return String(self[outStartIndex..<outEndIndex])
    }

    var scalars: [Unicode.Scalar] { Array(unicodeScalars) }

    var endingWithNewLine: String {
        let isEndsWithNewLines = unicodeScalars.last.map(CharacterSet.newlines.contains) ?? false
        return isEndsWithNewLines ? self : self + "\n"
    }
}
