
package tests

import "core:testing"
import "core:io"
import "core:log"

import "../core/formats/obj"


@(test)
obj_parser_test :: proc(t: ^testing.T) {

    reader, err := open_file_and_create_reader("res/tests/cube.obj")

    defer {
        err := io.close(reader)
        if err != nil {
            log.warnf("Failed to close a file! %v", err)
        }
    }

    if !testing.expectf(
        t,
        err == nil,
        "Failed to open a file! %v",
        err,
    ) {return}

    obj_parser := obj.parser_create(reader)
    defer obj.parser_destroy(&obj_parser)

    obj_info, ok := obj.parser_parse(&obj_parser)
    defer obj.info_destroy(obj_info)

    if (testing.expectf(
               t,
               ok,
               "Failed to parse the .obj file! \n%s",
               obj.parser_get_errors_string(&obj_parser),
           )) {
        return
    }

}
