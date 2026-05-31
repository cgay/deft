Module: deft-test-suite

define test test-string-to-version ()
  let v :: <semantic-version> = string-to-version("3.4-a1+b.1");
  assert-equal(3, v.version-major);
  assert-equal(4, v.version-minor);
  assert-equal(0, v.version-patch);
  assert-equal(#("a1"), v.version-pre-release);
  assert-equal(#["b", 1], v.version-build-metadata);
  for (vstring in #["2.-3.4",
                    "2",           // need at least major.minor
                    "2.",
                    "2.3.",
                    "2.3.4.5",
                    "3.4.0-a*1+b1",   // * invalid
                    "3.4.0-a1+b&1",   // & invalid
                    "3.4.0-a..1+b1",  // .. invalid
                    "3.4.0-a1+b..1"]) // .. invalid
    assert-condition(<package-error>, string-to-version(vstring),
                     "for vstring = %=", vstring);
  end;
  local
    method semver (maj, min, pat, pre, build)
      make(<semantic-version>,
           major: maj, minor: min, patch: pat,
           pre-release: pre, build-metadata: build)
    end method;
  for (item in list(list("0.0.0",        semver(0, 0, 0, #[], #[])),
                    list("3.4.0",        semver(3, 4, 0, #[], #[])),
                    list("3.4",          semver(3, 4, 0, #[], #[])),
                    list("3.4.0-alpha",  semver(3, 4, 0, #["alpha"], #[])),
                    list("3.4.0+b1",     semver(3, 4, 0, #[], #["b1"])),
                    list("3.4.0-a1+b1",  semver(3, 4, 0, #["a1"], #["b1"])),
                    list("3.4.0-a.1+b1", semver(3, 4, 0, #["a", 1], #["b1"])),
                    list("3.4.0-a1+b.1", semver(3, 4, 0, #["a1"], #["b", 1])),
                    list("2018.12.25",   semver(2018, 12, 25, #[], #[])),
                    list("LAtest", $latest),
                    list("master", make(<branch-version>, branch: "master")),
                    list("a.b.c", make(<branch-version>, branch: "a.b.c"))))
    let (vstring, want) = apply(values, item);
    assert-no-errors(string-to-version(vstring),
                     "for vstring = %=", vstring);
    assert-equal(want, string-to-version(vstring),
                 "for vstring = %=", vstring);
  end;
end test;

define test version-=-test ()
  for (item in #[#["latest", "latest", #t],
                 #["1.0.0", "1.0.0", #t],
                 #["0.1.0", "0.2.0", #f]])
    let (s1, s2, want) = apply(values, item);
    let v1 = string-to-version(s1);
    let v2 = string-to-version(s2);
    let got = v1 = v2;
    assert-equal(got, want,
                 format-to-string("got %=, want %= for 'version(%s) = version(%s)'",
                                  got, want, s1, s2));
  end;
end test;

define test version-<-test ()
  for (item in #[#["1.0.0",  "2.0.0", #t],  // major
                 #["1.0.0",  "1.0.0", #f],
                 #["2.0.0",  "1.0.0", #f],

                 #["0.1.0",  "0.2.0", #t],  // minor
                 #["1.2.1",  "1.2.1", #f],
                 #["1.2.1",  "1.3.0", #t],

                 #["1.2.3",  "1.2.4", #t],  // patch
                 #["1.2.3",  "1.2.3", #f],
                 #["1.2.4",  "1.2.3", #f]])
    let (s1, s2, want) = apply(values, item);
    let v1 = string-to-version(s1);
    let v2 = string-to-version(s2);
    let got = v1 < v2;
    check-equal(format-to-string("got %=, want %= for 'version(%s) < version(%s)'",
                                 got, want, s1, s2),
                got, want);
  end;

  // Examples from https://semver.org/#spec-item-11
  let versions = #["1.0.0", "2.0.0", "2.1.0", "2.1.1"];
  for (i from 0 to versions.size - 2)
    let v1 = versions[i];
    let v2 = versions[i + 1];
    assert-true(string-to-version(v1) < string-to-version(v2),
                "%= < %=", v1, v2);
  end;
  assert-true(string-to-version("1.0.0-alpha") < string-to-version("1.0.0"));
  let versions
    = #["1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta",
        "1.0.0-beta.2", "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0"];
  for (i from 0 to versions.size - 2)
    let v1 = versions[i];
    let v2 = versions[i + 1];
    assert-true(string-to-version(v1) < string-to-version(v2),
                "%= < %=", v1, v2);
  end;
end test;
