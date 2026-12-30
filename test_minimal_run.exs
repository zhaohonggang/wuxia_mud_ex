IO.puts("=== Test minimal: single_quote then comma in string ===")
content = File.read!("test_minimal.ucl")
IO.puts("Input: #{inspect(content)}")
result = Elias.parse(content)
IO.inspect(result, label: "Parsed")

IO.puts("\n=== Test: just comma after word ===")
content2 = File.read!("test_input.ucl")
# Actually test_input.ucl is the failing one. Let me test a simpler one.
IO.puts("Skipping - will test separately")
