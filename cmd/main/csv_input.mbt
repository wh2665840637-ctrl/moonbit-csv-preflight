///|
priv suberror InputError {
  InputError(String)
}

///|
fn key_column(
  table : @csv.CsvTable,
  path : String,
  key : String,
) -> Int32 raise InputError {
  match table.column_index(key) {
    Some(index) => index
    None => raise InputError("'\{path}' is missing key column '\{key}'")
  }
}

///|
fn read_csv(path : String) -> @csv.CsvTable raise InputError {
  let bytes = @fs.read_file_to_bytes(path) catch {
    IOError(message) => raise InputError("cannot read '\{path}': \{message}")
  }
  let contents = @utf8.decode(bytes[:]) catch {
    _ =>
      raise InputError(
        "invalid UTF-8 in '\{path}': export the file as UTF-8 CSV",
      )
  }
  match @csv.parse_csv(contents) {
    Ok(table) => {
      // Check for blank names without changing exact column matching.
      for index, name in table.headers {
        if name.trim().is_empty() {
          raise InputError(
            "invalid CSV '\{path}': header column \{index + 1}: blank name",
          )
        }
      }
      table
    }
    Err(error) =>
      raise InputError("invalid CSV '\{path}': \{describe_csv_error(error)}")
  }
}

///|
fn describe_csv_error(error : @csv.CsvError) -> String {
  match error {
    EmptyDocument => "the file has no header row"
    EmptyHeader(line~, column~) =>
      "line \{line}, column \{column}: empty header"
    DuplicateHeader(name~, column~) =>
      "header column \{column}: duplicate name '\{name}'"
    UnexpectedQuote(line~, column~) =>
      "line \{line}, column \{column}: unexpected quote"
    CharactersAfterQuote(line~, column~) =>
      "line \{line}, column \{column}: unexpected text after a closing quote"
    UnterminatedQuote(line~, column~) =>
      "line \{line}, column \{column}: quoted field is not closed"
    RowWidthMismatch(line~, expected~, actual~) =>
      "line \{line}: expected \{expected} fields, found \{actual}"
    InvalidLineEnding(line~, column~) =>
      "line \{line}, column \{column}: invalid line ending"
  }
}
