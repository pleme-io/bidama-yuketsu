use("yuketsu/kumu", [:items])

def main()
  files = split(trim(read_file(argv_get(0))), line_break)
  t0 = now_ms
  out = par_map(
    fn(f)
      begin
        items(read_file(f))
        nil
      rescue e
        "#{f}: #{e.message}"
      end
    end,
    files
  )
  bad = filter((x) -> x != nil, out)
  write_stdout(
    unlines(
      cons(
        "#{length(files)} files, #{length(bad)} refused, #{now_ms - t0} ms",
        take(40, bad)
      )
    )
  )
end
