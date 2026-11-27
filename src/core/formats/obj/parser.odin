package obj

import "core:fmt"
import "core:io"
import "core:simd"
import "core:strconv"
import "core:strings"

Invalid_Face: i64 : -1

ObjParser :: struct {
    lexer:                  ObjLexer,
    curr_token, peek_token: Token,
    info:                   ObjInfo,
    errors:                 [dynamic]string,
}

@(private)
ObjModel :: struct {
    vert_pos:       [dynamic]f32,
    vert_tex:       [dynamic]f32,
    vert_norm:      [dynamic]f32,
    vert_par_space: [dynamic]f32,
    polygon_faces:  [dynamic]i64,
}

@(private)
ObjGroup :: struct {
    name:  string,
    model: ObjModel,
}

@(private)
ObjInfo :: struct {
    groups: [dynamic]ObjGroup,
}

parser_create :: proc(reader: io.Reader) -> ObjParser {

    parser: ObjParser
    parser.lexer = lexer_create(reader)
    parser.curr_token = lexer_next_token(&parser.lexer)
    parser.peek_token = lexer_next_token(&parser.lexer)

    return parser
}

parser_next_token :: proc(par: ^ObjParser) {
    par.curr_token = par.peek_token
    par.peek_token = lexer_next_token(&par.lexer)
}

parser_destroy :: proc(par: ^ObjParser) {
    lexer_destroy(&par.lexer)
    delete(par.errors)
}

parser_get_errors_string :: proc(par: ^ObjParser) -> string {
    str_builder: strings.Builder
    strings.builder_init(&str_builder)

    for &err in par.errors {
        _ = strings.write_string(&str_builder, fmt.tprintfln("ERROR: %s", err))
    }

    return strings.to_string(str_builder)
}

@(private)
parse_attribute :: proc(par: ^ObjParser, info: ^ObjInfo) {

    #partial switch par.curr_token.type {
    case .Group:
        group_name: string

        if check_peek_token(par, .String) {
            group_name = strings.clone(par.peek_token.data)
            parser_next_token(par)
        } else {
            group_name = fmt.tprintf("Group_%d", len(info.groups))
        }

        new_group: ObjGroup = {
            name = group_name,
        }

        append(&par.info.groups, new_group)
    case .VertexPosition:
        parse_vertex_position(par, info)
    case .VertexNormal:
        parse_vertex_normal(par, info)
    case .VertexTexture:
        parse_vertex_texture(par, info)
    case .VertexParameterSpace:
        parse_vertex_param_space(par, info)
    case .PolygonFaceElement:
        parse_face_element(par, info)
    case:
        create_error(
            par,
            "Unrecognized or unsupported %v token!",
            par.curr_token.type,
        )
    }
}

@(private)
create_error :: proc(par: ^ObjParser, msg: string, args: ..any) {
    append(&par.errors, fmt.tprintf(msg, args))
}

@(private)
check_curr_token :: proc(par: ^ObjParser, type: TokenType) -> bool {
    if par.curr_token.type == type {
        return true
    }

    create_error(
        par,
        "Unexpected token! Expected %v, got %v!",
        type,
        par.curr_token.type,
    )
    return false
}

@(private)
check_peek_token :: proc(par: ^ObjParser, type: TokenType) -> bool {
    if par.peek_token.type == type {
        return true
    }

    create_error(
        par,
        "Unexpected token! Expected %v, got %v!",
        type,
        par.peek_token.type,
    )
    return false
}

@(private)
get_last_group :: #force_inline proc(par: ^ObjParser) -> ^ObjGroup {
    return &par.info.groups[len(par.info.groups) - 1]
}

@(private)
parse_vertex_position :: proc(par: ^ObjParser, info: ^ObjInfo) {

    model := &get_last_group(par).model
    pos_index := len(model.vert_pos)

    append(&model.vert_pos, 0.0, 0.0, 0.0, 1.0)
    pos_slice := model.vert_pos[pos_index:]

    for i in 0 ..< 3 {
        parser_next_token(par)
        if !check_curr_token(par, .Number) {
            continue
        }

        value, ok := strconv.parse_f32(par.curr_token.data)
        if !ok {
            create_error(
                par,
                "Failed to parse a vertex position value! %s is an invalid format!",
                par.curr_token.data,
            )
            continue
        }

        pos_slice[i] = value
    }

    // w-component is optional. If not defined, leave it as 1.0
    if !check_peek_token(par, .Number) {
        return
    }

    parser_next_token(par)

    value, ok := strconv.parse_f32(par.curr_token.data)
    if !ok {
        create_error(
            par,
            "Failed to parse a vertex position value! %s is an invalid format!",
            par.curr_token.data,
        )
        return
    }


    pos_slice[3] = value
}

@(private)
parse_vertex_normal :: proc(par: ^ObjParser, info: ^ObjInfo) {
    model := &get_last_group(par).model
    norm_index := len(model.vert_norm)
    append(&model.vert_norm, 0.0, 0.0, 0.0)

    for i in 0 ..< 3 {
        parser_next_token(par)
        if !check_curr_token(par, .Number) {
            continue
        }

        value, ok := strconv.parse_f32(par.curr_token.data)
        if !ok {
            create_error(
                par,
                "Failed to parse a vertex normal value! %s is an invalid format!",
                par.curr_token.data,
            )
            continue
        }

        model.vert_norm[norm_index + i] = value
    }
}

@(private)
parse_vertex_texture :: proc(par: ^ObjParser, info: ^ObjInfo) {
    model := &get_last_group(par).model
    tex_index := len(model.vert_tex)
    append(&model.vert_tex, 0.0, 0.0, 0.0)

    for i in 0 ..< 2 {
        parser_next_token(par)
        if !check_curr_token(par, .Number) {
            continue
        }

        value, ok := strconv.parse_f32(par.curr_token.data)
        if !ok {
            create_error(
                par,
                "Failed to parse a vertex position value! %s is an invalid format!",
                par.curr_token.data,
            )
            continue
        }

        model.vert_tex[tex_index + i] = value
    }

    // w-component is optional. If not defined, leave it as 0.0
    if !check_peek_token(par, .Number) {
        return
    }

    parser_next_token(par)

    value, ok := strconv.parse_f32(par.curr_token.data)
    if !ok {
        create_error(
            par,
            "Failed to parse a vertex position value! %s is an invalid format!",
            par.curr_token.data,
        )
        return
    }


    model.vert_pos[tex_index + 2] = value
}

@(private)
parse_vertex_param_space :: proc(par: ^ObjParser, info: ^ObjInfo) {
    model := get_last_group(par).model
    par_space_index := len(model.vert_par_space)
    append(&model.vert_par_space, 0.0, 0.0, 0.0)

    parser_next_token(par)
    if check_curr_token(par, .Number) {
        value, ok := strconv.parse_f32(par.curr_token.data)
        if !ok {
            create_error(
                par,
                "Failed to parse a vertex position value! %s is an invalid format!",
                par.curr_token.data,
            )
        } else {
            model.vert_pos[par_space_index + 0] = value
        }
    }


    // v-component and w-component is optional. If not defined, leave it as 1.0
    for i in 1 ..< 3 {
        if !check_peek_token(par, .Number) {
            return
        }

        parser_next_token(par)

        value, ok := strconv.parse_f32(par.curr_token.data)
        if !ok {
            create_error(
                par,
                "Failed to parse a vertex position value! %s is an invalid format!",
                par.curr_token.data,
            )
            continue
        }

        model.vert_pos[par_space_index + i] = value
    }

}

parse_face_elem_index :: proc(par: ^ObjParser, str: string) -> (i64, bool) {
    value, ok := strconv.parse_uint(str)

    if !ok || value < 1 {
        create_error(
            par,
            "Failed to parse a face element value! %s is an invalid format! Has to be 1-based index!",
            par.curr_token.data,
        )
        return -1, false
    }

    return i64(value - 1), true
}

// TODO: Aparrently faces can also support quadrilaterals (quads)? Maybe
// Check it out. Parsing triangles for now.
@(private)
parse_face_element :: proc(par: ^ObjParser, info: ^ObjInfo) {
    ONLY_POSITIONS_PATT :: #simd[16]u8 {
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
    }

    // 1//2  3//4  5//6
    POSITIONS_AND_NORMALS_PATT :: #simd[16]u8 {
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
    }
    // 1/2 3/4 5/6 
    POSITIONS_AND_TEX_COORDS_PATT :: #simd[16]u8 {
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
        u8(TokenType.None),
    }

    ALL_ATTRIBUTES_PATT :: #simd[16]u8 {
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.FwdSlash),
        u8(TokenType.Number),
        u8(TokenType.None),
    }

    // WARN: Have to take pointer to the dynamic array, otherwise it will copy!
    faces := &get_last_group(par).model.polygon_faces
    begin_index := len(faces)
    append(faces, -1, -1, -1, -1, -1, -1, -1, -1, -1)

    is_token_num_or_slash := proc(token: ^Token) -> bool {
        return token.type == .FwdSlash || token.type == .Number
    }

    // Match a given pattern to the tested array of TokenTypes. If all
    // Types match the pattern (with the card(...) == 8) then return true
    is_pattern_eq := proc(pattern: #simd[16]u8, types: #simd[16]u8) -> bool {
        return card(simd.extract_lsbs(simd.lanes_eq(pattern, types))) == 8
    }

    // Copying is ok. String is a shallow copy
    face_el_tokens: #soa[16]Token
    idx: u32 = 0

    for idx < 15 && is_token_num_or_slash(&par.peek_token) {
        parser_next_token(par)
        if !is_token_num_or_slash(&par.curr_token) {
            create_error(
                par,
                "Failed to parse a face element! Face element can contain only 1-based indices or forward slashes. Encountered %v",
                par.curr_token.type,
            )
            return
        }
        face_el_tokens[idx] = par.curr_token
        idx += 1
    }

    simd_types := simd.from_array(transmute([16]u8)face_el_tokens.type)

    switch {
    // Here we can safely assume that the tokens are correct and can snatch
    // the values directly. We don't have to test any other tokens.
    case is_pattern_eq(ONLY_POSITIONS_PATT, simd_types):
        for i in 0..<3 {
            value, ok := parse_face_elem_index(par, face_el_tokens.data[i])
            if !ok {
                return
            }
            faces[begin_index + i * 3] = value
        }
    // Here we can safely assume that the tokens are correct and can snatch
    // the values directly. We don't have to test any other tokens.
    case is_pattern_eq(POSITIONS_AND_TEX_COORDS_PATT, simd_types):
        for i in 0..<3{
            faces_slice := faces[begin_index + i * 3:3]
            value, ok := parse_face_elem_index(par, face_el_tokens.data[i * 3])
            if !ok {
                return
            }

            faces_slice[0] = value
            value, ok = parse_face_elem_index(par, face_el_tokens.data[i * 3 + 2])
            if !ok {
                return
            }
            faces_slice[1] = value
        }
    case is_pattern_eq(POSITIONS_AND_NORMALS_PATT, simd_types):
        for i in 0..<3{
            faces_slice := faces[begin_index + i * 3:3]
            value, ok := parse_face_elem_index(par, face_el_tokens.data[i * 4])
            if !ok {
                return
            }

            faces_slice[0] = value
            value, ok = parse_face_elem_index(par, face_el_tokens.data[i * 4 + 3])
            if !ok {
                return
            }
            faces_slice[2] = value
        }
    case is_pattern_eq(ALL_ATTRIBUTES_PATT, simd_types):
        for i in 0..<3{
            faces_slice := faces[begin_index + i * 3:3]
            value, ok := parse_face_elem_index(par, face_el_tokens.data[i * 5])
            if !ok {
                return
            }

            faces_slice[0] = value
            value, ok = parse_face_elem_index(par, face_el_tokens.data[i * 5 + 2])
            if !ok {
                return
            }

            faces_slice[1] = value
            value, ok = parse_face_elem_index(par, face_el_tokens.data[i * 5 + 4])
            if !ok {
                return
            }

            faces_slice[2] = value
        }
    }



}

parser_parse :: proc(par: ^ObjParser) -> (ObjInfo, bool) {
    info: ObjInfo

    for par.curr_token.type != .EOF {
        parse_attribute(par, &info)
        parser_next_token(par)
    }

    return info, len(par.errors) == 0
}


obj_info_destroy :: proc(info: ^ObjInfo) {


}

