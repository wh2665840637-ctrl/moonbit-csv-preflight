///|
fn save_merged_csv(path : String, csv : String) -> Unit raise InputError {
  let error = write_new_utf8_file(path, csv)
  if !error.is_empty() {
    raise InputError(
      "cannot save CSV to \{Json::string(path).stringify()}: \{error}",
    )
  }
}

///|
// Stage on the same filesystem, then publish the complete file without replacing
// an existing name. Two concurrent writers cannot both claim the destination.
extern "js" fn write_new_utf8_file(path : String, csv : String) -> String =
  #| (destination, csv) => {
  #|   let staging;
  #|   let file;
  #|   const fs = process.getBuiltinModule('node:fs');
  #|   const path = process.getBuiltinModule('node:path');
  #|   try {
  #|     staging = fs.mkdtempSync(path.join(path.dirname(destination), '.csv-preflight-'));
  #|     file = path.join(staging, 'merged.csv');
  #|     fs.writeFileSync(file, csv, { encoding: 'utf8', flag: 'wx' });
  #|     fs.linkSync(file, destination);
  #|     return '';
  #|   } catch (error) {
  #|     return error.code === 'EEXIST' ? 'destination already exists' : error.message;
  #|   } finally {
  #|     if (file !== undefined) {
  #|       try { fs.unlinkSync(file); } catch {}
  #|     }
  #|     if (staging !== undefined) {
  #|       try { fs.rmdirSync(staging); } catch {}
  #|     }
  #|   }
  #| }
