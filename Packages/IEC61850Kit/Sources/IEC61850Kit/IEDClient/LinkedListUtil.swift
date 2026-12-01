// LinkedListUtil.swift — safe iteration and destruction of libiec61850
// LinkedLists (char* or MmsVariableSpecification* elements).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import Darwin

public enum LinkedListUtil {
    /// Copies all `char*` elements of a list, then destroys the list and
    /// frees every element (the library returns malloc'd string copies).
    public static func strings(_ list: LinkedList?) -> [String] {
        guard let list else { return [] }
        defer { LinkedList_destroyDeep(list, free) }
        var result: [String] = []
        var element = LinkedList_getNext(list)
        while let current = element {
            if let data = current.pointee.data {
                result.append(String(cString: data.assumingMemoryBound(to: CChar.self)))
            }
            element = LinkedList_getNext(current)
        }
        return result
    }

    /// Copies all MmsVariableSpecification* elements of a list.
    public static func variableSpecifications(_ list: LinkedList?) -> [UnsafeMutablePointer<MmsVariableSpecification>] {
        guard let list else { return [] }
        defer { destroy(list) }
        var result: [UnsafeMutablePointer<MmsVariableSpecification>] = []
        var element = LinkedList_getNext(list)
        while let current = element {
            if let data = current.pointee.data {
                result.append(data.assumingMemoryBound(to: MmsVariableSpecification.self))
            }
            element = LinkedList_getNext(current)
        }
        return result
    }

    /// Destroys a LinkedList without freeing its data elements.
    public static func destroy(_ list: LinkedList?) {
        guard let list else { return }
        LinkedList_destroy(list)
    }

    /// Builds a LinkedList of C strings, calls `body`, then frees both the
    /// list nodes and the copies. The strings only need to stay alive for
    /// the duration of the libiec61850 call (it copies what it needs).
    static func withCStringList<T>(_ strings: [String], _ body: (LinkedList) throws -> T) rethrows -> T {
        guard let list = LinkedList_create() else {
            preconditionFailure("LinkedList_create failed")
        }
        var copies: [UnsafeMutablePointer<CChar>] = []
        copies.reserveCapacity(strings.count)
        for string in strings {
            // Extra bytes: the library may edit the FCDA text in place.
            let size = string.utf8.count + 8
            let copy = UnsafeMutablePointer<CChar>.allocate(capacity: size)
            copy.initialize(repeating: 0, count: size)
            _ = string.withCString { source in
                strncpy(copy, source, size - 1)
            }
            copies.append(copy)
            LinkedList_add(list, UnsafeMutableRawPointer(copy))
        }
        defer {
            LinkedList_destroyStatic(list)
            for copy in copies {
                copy.deallocate()
            }
        }
        return try body(list)
    }

    /// Walks a list of `MmsValue*` access results, copying each data-access
    /// error, then deletes the values and the list.
    static func dataAccessErrors(_ list: LinkedList?) -> [MmsDataAccessError] {
        guard let list else { return [] }
        var result: [MmsDataAccessError] = []
        var element = LinkedList_getNext(list)
        while let current = element {
            if let data = current.pointee.data {
                let value = OpaquePointer(data)
                if MmsValue_getType(value) == CIEC61850.MMS_DATA_ACCESS_ERROR {
                    result.append(MmsValue_getDataAccessError(value))
                } else {
                    result.append(CIEC61850.DATA_ACCESS_ERROR_SUCCESS)
                }
                MmsValue_delete(value)
            }
            element = LinkedList_getNext(current)
        }
        LinkedList_destroy(list)
        return result
    }
}
