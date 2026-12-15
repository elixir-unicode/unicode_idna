defmodule Unicode.IDNA.HostTest do
  use ExUnit.Case, async: true

  alias Unicode.IDNA.TestData

  describe "host_to_ascii/2" do
    test "converts a domain name and keeps a port and a trailing root dot" do
      assert Unicode.IDNA.host_to_ascii("Bücher.DE") == {:ok, "xn--bcher-kva.de"}
      assert Unicode.IDNA.host_to_ascii("bücher.de:8080") == {:ok, "xn--bcher-kva.de:8080"}
      assert Unicode.IDNA.host_to_ascii("bücher.de.") == {:ok, "xn--bcher-kva.de."}
      assert Unicode.IDNA.host_to_ascii("bücher.de.:443") == {:ok, "xn--bcher-kva.de.:443"}
      assert Unicode.IDNA.host_to_ascii("bücher。de。") == {:ok, "xn--bcher-kva.de."}
      assert Unicode.IDNA.host_to_ascii("localhost:4000") == {:ok, "localhost:4000"}
    end

    test "returns IPv4 addresses in canonical form" do
      assert Unicode.IDNA.host_to_ascii("127.0.0.1") == {:ok, "127.0.0.1"}
      assert Unicode.IDNA.host_to_ascii("127.0.0.1:4000") == {:ok, "127.0.0.1:4000"}
      assert Unicode.IDNA.host_to_ascii("127.0.0.1.") == {:ok, "127.0.0.1"}
      assert Unicode.IDNA.host_to_ascii("１２７.０.０.１") == {:ok, "127.0.0.1"}
    end

    test "refuses a name ending in a number that is not a strict IPv4 address" do
      for host <- ["0127.0.0.1", "127.1", "0x7f.0.0.1", "1.2.3.256", "a.123", "a.0x1f", "123"] do
        assert Unicode.IDNA.host_to_ascii(host) == {:error, :invalid_ip_address}, host
      end

      assert Unicode.IDNA.host_to_ascii("a.0xyz") == {:ok, "a.0xyz"}
    end

    test "writes IPv6 addresses as the URL Standard does" do
      assert Unicode.IDNA.host_to_ascii("::1") == {:ok, "::1"}
      assert Unicode.IDNA.host_to_ascii("::") == {:ok, "::"}
      assert Unicode.IDNA.host_to_ascii("::2") == {:ok, "::2"}
      assert Unicode.IDNA.host_to_ascii("0:0:0:0:0:0:0:1") == {:ok, "::1"}
      assert Unicode.IDNA.host_to_ascii("::ffff:1.2.3.4") == {:ok, "::ffff:102:304"}
      assert Unicode.IDNA.host_to_ascii("2001:db8:0:0:1:0:0:1") == {:ok, "2001:db8::1:0:0:1"}
      assert Unicode.IDNA.host_to_ascii("2001:0:0:1:0:0:0:1") == {:ok, "2001:0:0:1::1"}
      assert Unicode.IDNA.host_to_ascii("2001:db8:0:1:1:1:1:1") == {:ok, "2001:db8:0:1:1:1:1:1"}
      assert Unicode.IDNA.host_to_ascii("[2001:DB8::A]:443") == {:ok, "[2001:db8::a]:443"}
    end

    test "a bare IPv6 address takes no port" do
      assert Unicode.IDNA.host_to_ascii("::1:4000") == {:ok, "::1:4000"}
      assert Unicode.IDNA.host_to_ascii("[::1]:4000") == {:ok, "[::1]:4000"}
    end

    test "refuses malformed IP literals and IPv6 zones" do
      for host <- ["[::1", "[1.2.3.4]", "[fe80::1%25eth0]", "fe80::1%lo0", "a:b:c", "[]"] do
        assert Unicode.IDNA.host_to_ascii(host) == {:error, :invalid_ip_address}, host
      end
    end

    test "accepts ports from 0 to 65535 and writes them in decimal" do
      assert Unicode.IDNA.host_to_ascii("bücher.de:0") == {:ok, "xn--bcher-kva.de:0"}
      assert Unicode.IDNA.host_to_ascii("bücher.de:080") == {:ok, "xn--bcher-kva.de:80"}
      assert Unicode.IDNA.host_to_ascii("bücher.de:65535") == {:ok, "xn--bcher-kva.de:65535"}
    end

    test "refuses other ports" do
      for host <- [
            "bücher.de:",
            "bücher.de:65536",
            "bücher.de:-1",
            "bücher.de:８０",
            "bücher.de:1e3",
            "[::1]x",
            "[::1]:",
            "bücher.de:000080"
          ] do
        assert Unicode.IDNA.host_to_ascii(host) == {:error, :invalid_port}, host
      end
    end

    test "returns the UTS #46 error for a name that fails processing" do
      assert Unicode.IDNA.host_to_ascii("") == {:error, :empty_label}
      assert Unicode.IDNA.host_to_ascii(".") == {:error, :empty_label}
      assert Unicode.IDNA.host_to_ascii(":80") == {:error, :empty_label}
      assert Unicode.IDNA.host_to_ascii("not_valid.com") == {:error, :disallowed}
      assert Unicode.IDNA.host_to_ascii("bücher.de：80") == {:error, :disallowed}
      assert Unicode.IDNA.host_to_ascii("xn--zz.com") == {:error, :punycode_invalid}
    end

    test "applies options to the name" do
      assert Unicode.IDNA.host_to_ascii("a_b.com:80", use_std3_ascii_rules: false) ==
               {:ok, "a_b.com:80"}
    end

    test "returns :invalid_input for anything that is not a UTF-8 string" do
      for input <- [nil, :atom, 42, ["bücher.de"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Unicode.IDNA.host_to_ascii(input) == {:error, :invalid_input}, inspect(input)
      end
    end

    test "returns :invalid_options for invalid options, IP addresses included" do
      for options <- TestData.invalid_options(), host <- ["bücher.de", "127.0.0.1", "[::1]"] do
        assert Unicode.IDNA.host_to_ascii(host, options) == {:error, :invalid_options},
               inspect({host, options})
      end
    end
  end

  describe "host_to_unicode/2" do
    test "converts a domain name and keeps a port and a trailing root dot" do
      assert Unicode.IDNA.host_to_unicode("XN--BCHER-KVA.DE") == {:ok, "bücher.de"}
      assert Unicode.IDNA.host_to_unicode("xn--bcher-kva.de:8080") == {:ok, "bücher.de:8080"}
      assert Unicode.IDNA.host_to_unicode("xn--bcher-kva.de.") == {:ok, "bücher.de."}
    end

    test "returns IP addresses as host_to_ascii/2 does" do
      assert Unicode.IDNA.host_to_unicode("127.0.0.1:4000") == {:ok, "127.0.0.1:4000"}
      assert Unicode.IDNA.host_to_unicode("[0:0::1]:4000") == {:ok, "[::1]:4000"}
      assert Unicode.IDNA.host_to_unicode("１２７.０.０.１") == {:ok, "127.0.0.1"}
      assert Unicode.IDNA.host_to_unicode("1.2.3.256") == {:error, :invalid_ip_address}
    end

    test "refuses what host_to_ascii/2 refuses" do
      assert Unicode.IDNA.host_to_unicode("bücher.de:65536") == {:error, :invalid_port}
      assert Unicode.IDNA.host_to_unicode("fe80::1%lo0") == {:error, :invalid_ip_address}
      assert Unicode.IDNA.host_to_unicode("xn--zz.com") == {:error, :punycode_invalid}
      assert Unicode.IDNA.host_to_unicode(nil) == {:error, :invalid_input}
      assert Unicode.IDNA.host_to_unicode("[::1]", check_bidi: 1) == {:error, :invalid_options}
    end
  end

  describe "host_to_display/2" do
    test "shows the host's domain name as to_display/2 does" do
      assert Unicode.IDNA.host_to_display("xn--bcher-kva.de:8080") == {:ok, "bücher.de:8080"}
      assert Unicode.IDNA.host_to_display("аррӏе.com:443") == {:ok, "xn--80ak6aa92e.com:443"}

      assert Unicode.IDNA.host_to_display("рус.рф.", allowed_confusable_scripts: [:cyrillic]) ==
               {:ok, "рус.рф."}
    end

    test "returns IP addresses in canonical form" do
      assert Unicode.IDNA.host_to_display("[0:0::1]:4000") == {:ok, "[::1]:4000"}
      assert Unicode.IDNA.host_to_display("127.0.0.1") == {:ok, "127.0.0.1"}
    end

    test "returns the error host_to_ascii/2 returns" do
      assert Unicode.IDNA.host_to_display("bücher.de:65536") == {:error, :invalid_port}
      assert Unicode.IDNA.host_to_display(nil) == {:error, :invalid_input}

      assert Unicode.IDNA.host_to_display("[::1]", restriction_level: :bogus) ==
               {:error, :invalid_options}
    end
  end
end
