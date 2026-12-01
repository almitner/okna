// build.sh validates the destination before selecting create or replace.
import Darwin

let arguments = CommandLine.arguments
let flags = arguments[1] == "replace" ? RENAME_SWAP : RENAME_EXCL
if renamex_np(arguments[2], arguments[3], UInt32(flags)) != 0 {
    perror("renamex_np")
    exit(1)
}
