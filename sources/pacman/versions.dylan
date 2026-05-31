Module: %pacman
Synopsis: Support for semantic versions a la https://semver.org


define abstract class <version> (<object>)
end class;

define method print-object
    (v :: <version>, stream :: <stream>) => ()
  if (*print-escape?*)
    printing-object (v, stream)
      version-to-stream(v, stream);
    end;
  else
    version-to-stream(v, stream);
  end;
end method;

// A semantic version as per the http://semver.org 2.0 specification.
define class <semantic-version> (<version>)
  constant slot version-major :: <int>, required-init-keyword: major:;
  constant slot version-minor :: <int>, required-init-keyword: minor:;
  constant slot version-patch :: <int>, required-init-keyword: patch:;
  // A sequence of "identifiers", each of which may be non-negative int or string.
  constant slot version-pre-release :: <seq> = #[], init-keyword: pre-release:;
  constant slot version-build-metadata :: <seq> = #[], init-keyword: build-metadata:;
end class;

// version-branch returns the name of the branch to checkout. For example "master" for
// branch versions or "v1.2.3-alpha" for semantic versions. For Git this can be thought
// of as the value of the `git clone --branch` flag; for example it may be a tag.
define generic version-branch (v :: <version>) => (branch :: <string>);

// Releases must be tagged with the SemVer prefixed by "v".
define method version-branch
    (v :: <semantic-version>) => (branch :: <string>)
  concat("v", v.version-to-string)
end;

// A branch version, such as "master" or "cdb4af3".  Branch versions can't be published
// in the catalog and are only intended to be used during development, in which case they
// would be installed in the package directory under the branch name.  This is intended
// to provide an escape hatch for developers to use a package version that hasn't been
// published yet. For example, perhaps when developing in coordination with another
// person who's actively working on a dependency package.
//
// TODO: as of June 2026 this is essentially unused and untested.
define class <branch-version> (<version>)
  constant slot version-branch :: <string>, required-init-keyword: branch:;
end class;

// <latest> is a special version representing whatever the latest Semantic Version is for
// a package. There is no way to compare <latest> to <branch-version>, and there is no
// need to compare it to <semantic-version> since semantic versions in the catalog are
// always sorted newest to oldest. <latest> is only allowed as a dependency in
// dylan-package.json files, not in the catalog.
define class <latest> (<version>, <singleton-object>) end;

define constant $latest :: <latest> = make(<latest>);


// version-to-string returns the string representation of the version. For semantic
// versions this is the bare "1.2.3" the patch number is always included, even if zero.
define generic version-to-string (v :: <version>) => (s :: <string>);

define method version-to-string
    (v :: <semantic-version>) => (s :: <string>)
  with-output-to-string (stream)
    version-to-stream(v, stream)
  end
end method;

define method version-to-string
    (v :: <branch-version>) => (s :: <string>)
  v.version-branch
end method;

define method version-to-string
    (v :: <latest>) => (s :: <string>)
  "latest"
end method;


// Parse a version from a string.
define generic string-to-version (s :: <string>) => (v :: <version>);

// Pretty much matches the spec except that we allow the patch version to be omitted.
// Examples: 1.2.3, 1.2, 1.2.3-alpha, 1.2-beta+build-001, 1.2.3+build-002
define constant $semver-regex
  = #:regex:{^(\d+)\.(\d+)(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?(?:\+([0-9A-Za-z.-]+))?$};

// Parse a version from a string such as "1.0" or "1.0.2". Major and minor version are
// required. If patch is omitted it defaults to 0. Branch versions such as "master" are
// also allowed, and the special string "latest" refers to the latest numbered version.
define method string-to-version
    (input :: <string>) => (v :: <version>)
  if (input.empty?)
    package-error("empty version string not allowed");
  elseif (string-equal-ic?(input, "latest"))
    $latest
  elseif (input[0].alphabetic?)
    make(<branch-version>, branch: input)
  else
    let (match?, maj, min, pat, pre, build)
      = regex-search-strings($semver-regex, input);
    if (~match?)
      package-error("invalid version string, %=, must be SemVer, \"latest\", or a "
                      "branch name starting with an alphabetic character", input);
    end;
    local
      method parse-int (string, description)
        if (string.size > 1 & starts-with?(string, "0"))
          package-error("SemVer %s version must not have leading zeros: %s",
                        description, input);
        end;
        string-to-integer(string)
      end method,
      method parse-id (string, description)
        if (string.empty?)
          package-error("SemVer %s identifiers must not be empty "
                          "(\"..\" not allowed and no '.' at start or end "
                          "of %s string): %s in %s",
                        description, description, pre, input);
        elseif (decimal-digit?(string))
          string-to-integer(string)
        else
          string
        end
      end method;
    maj := parse-int(maj, "major");
    min := parse-int(min, "minor");
    pat := parse-int(pat | "0", "patch");
    pre := pre & map(rcurry(parse-id, "pre-release"),
                     split(pre, '.'));
    build := build & map(rcurry(parse-id, "build-metadata"),
                         split(build, '.'));
    make(<semantic-version>,
         major: maj, minor: min, patch: pat,
         pre-release: pre | #[],
         build-metadata: build | #[])
  end if
end method;


define sealed method as (class == <string>, v :: <version>) => (s :: <string>)
  version-to-string(v)
end method;

define sealed method as (class == <version>, s :: <string>) => (v :: <version>)
  string-to-version(s)
end method;

define method version-to-stream
    (v :: <semantic-version>, stream :: <stream>) => ()
  format(stream, "%d.%d.%d", v.version-major, v.version-minor, v.version-patch)
end method;

define method \=
    (v1 :: <semantic-version>, v2 :: <semantic-version>) => (_ :: <bool>)
  v1.version-major == v2.version-major
    & v1.version-minor == v2.version-minor
    & v1.version-patch == v2.version-patch
    & v1.version-pre-release = v2.version-pre-release
end method;

define method \=
    (v1 :: <branch-version>, v2 :: <branch-version>) => (_ :: <bool>)
  v1.version-branch = v2.version-branch
end method;

// https://semver.org/#spec-item-11
define method \<
    (v1 :: <semantic-version>, v2 :: <semantic-version>) => (_ :: <bool>)
  local
    method pre-release-< (p1 :: <seq>, p2 :: <seq>)
      if (p1 ~= p2)
        if (p2.empty?)
          #t                    // pre-release < no pre-release
        else
          let len1 = p1.size;
          let len2 = p2.size;
          iterate loop (i = 0)
            if (i == len1 | i == len2)
              len1 < len2
            else
              let id1 = p1[i];
              let id2 = p2[i];
              if (id1 = id2)
                loop(i + 1)
              else
                select (id1 by instance?)
                  <int> =>
                    select (id2 by instance?)
                      <int> => id1 < id2;
                      <string> => #t;
                    end;
                  <string> =>
                    select (id2 by instance?)
                      <int> => #f;
                      <string> => id1 < id2;
                    end;
                end select
              end if
            end if
          end iterate
        end if
      end if
    end method;
  v1.version-major < v2.version-major
    | (v1.version-major == v2.version-major
         & (v1.version-minor < v2.version-minor
              | (v1.version-minor == v2.version-minor
                   & (v1.version-patch < v2.version-patch
                        | (v1.version-patch == v2.version-patch
                             & pre-release-<(v1.version-pre-release,
                                             v2.version-pre-release))))))
end method;

// Branch versions are for active development (at least in my current conception of how
// things should work; this may change) so they are always newer (i.e., \>) than semantic
// versions.
define method \<
    (v1 :: <branch-version>, v2 :: <semantic-version>) => (_ :: <bool>)
  #f
end method;

define method \<
    (v1 :: <semantic-version>, v2 :: <branch-version>) => (_ :: <bool>)
  #t
end method;

define method \<
    (v1 :: <branch-version>, v2 :: <branch-version>) => (_ :: <bool>)
  v1.version-branch < v2.version-branch // arbitrary tie-breaker
end method;
