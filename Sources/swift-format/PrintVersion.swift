//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

/// The fork's own version, separate from upstream's numbering. The Release workflow refuses to
/// publish a version that differs from this one.
let forkVersion: String = "0.2.1"

func printVersionInformation() {
  print(forkVersion)
}
