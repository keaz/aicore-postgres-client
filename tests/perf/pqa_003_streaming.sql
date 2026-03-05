COPY (
  SELECT g.i, repeat('x', 1024)
  FROM generate_series(1, :stream_rows) AS g(i)
) TO STDOUT;
