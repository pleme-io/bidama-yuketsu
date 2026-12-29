use("moji", [:lines])
use("yuketsu/kumu", [:items])

def main()
  map(
    fn(f)
      t = read_file(f)
      t0 = now_ms
      n = length(items(t))
      write_stdout(
        "#{f} #{length(lines(t))} lines #{n} items #{now_ms - t0} ms#{line_break}"
      )
    end,
    argv
  )
end
