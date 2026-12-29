use("yuketsu/yomu", [:tokens])

def main()
  files = split(trim(read_file(argv_get(0))), line_break)
  t0 = now_ms
  bad = filter(
    (f) -> f != nil,
    par_map(
      fn(f)
        n = length(tokens(read_file(f))) rescue -1
        if n < 0
          f
        end
      end,
      files
    )
  )
  write_stdout(
    unlines(
      cons(
        "#{length(files)} files, #{length(bad)} refused, #{now_ms - t0} ms",
        take(20, bad)
      )
    )
  )
end
