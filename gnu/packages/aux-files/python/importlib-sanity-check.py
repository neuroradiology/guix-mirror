# GNU Guix --- Functional package management for GNU
# Copyright © 2025 Nicolas Graves <ngraves@ngraves.fr>
#
# This file is part of GNU Guix.
#
# GNU Guix is free software; you can redistribute it and/or modify it
# under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 3 of the License, or (at
# your option) any later version.
#
# GNU Guix is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with GNU Guix.  If not, see <http://www.gnu.org/licenses/>.

import argparse
import importlib
import os
import sys
import traceback
from importlib import metadata
from importlib.machinery import PathFinder


def find_distributions_in_path(path):
    """
    Find all distributions and top-level modules in the given path.

    This function assumes path is already in `sys.path`.
    Return a list of tuples (distribution, top-level modules).

    This is an 'inefficient' fallback to a seemingly simple issue, but there
    doesn't seem to be a robust way to get modules from
    `metadata.distributions` (see PEP794 https://peps.python.org/pep-0794).

    An alternative could be to iterate on all `metadata.distributions(path)`
    metadata, checking for PEP794 Import-Name or an equivalent guess
    (gives the module name to get with importlib), and only fallback on this
    more costly approach if this first try fails.
    Is it worth the additional complexity though, given the fallback would
    still be necessary?
    """
    module_to_dists = metadata.packages_distributions()

    def dist_with_modules(dist):
        return (dist, [
            module for module, dists in module_to_dists.items()
            if dist.name in dists
        ])

    return list(map(dist_with_modules, metadata.distributions(path=[path])))


def collect_propagated_names(propagated_paths):
    """Collect the (raw) names of every distribution found across the given
    propagated-input site-packages paths.  Deliberately packaging-free: it
    only relies on importlib.metadata, so it stays usable for bootstrap
    packages regardless of whether python-packaging is around."""
    return {
        dist.name
        for path in propagated_paths
        for dist, _modules in find_distributions_in_path(path)
    }


def truncate_version(version, version_type):
    """Truncate a Version to the precision denoted by version_type."""
    from packaging.version import Version
    n = 1 if version_type == "major" else 2
    return Version(".".join(str(part) for part in version.release[:n]))


def truncate_specifier(spec, version_type):
    """Truncate a single Specifier to the precision denoted by version_type."""
    from packaging.specifiers import Specifier
    from packaging.version import Version
    n = 1 if version_type == "major" else 2
    release = Version(spec.version).release[:n]
    return Specifier(f"{spec.operator}{'.'.join(str(part) for part in release)}")


def extract_extras(marker):
    """Collect every extra name compared in a marker, e.g. `extra == "dev"`."""
    from packaging.markers import Variable

    extras = set()

    def walk(node):
        if isinstance(node, tuple):
            lhs, _op, rhs = node
            if isinstance(lhs, Variable) and lhs.value == "extra":
                extras.add(rhs.value)
            elif isinstance(rhs, Variable) and rhs.value == "extra":
                extras.add(lhs.value)
        elif isinstance(node, list):
            for item in node:
                walk(item)

    walk(marker._markers)
    return extras


def is_extra_active(extra, include_extras, exclude_extras):
    """Check whether an extra should be checked, given the CLI selection."""
    from packaging.utils import canonicalize_name
    extra = canonicalize_name(extra)
    include_extras = {canonicalize_name(e) for e in include_extras}
    exclude_extras = {canonicalize_name(e) for e in exclude_extras}
    return extra in include_extras and extra not in exclude_extras


def requirement_applies(req, include_extras, exclude_extras):
    """Check whether a requirement's marker is satisfied and not excluded."""
    if not req.marker:
        return True
    # Evaluate as a base (no-extras) install first: this also correctly
    # resolves plain environment markers, e.g. python_version >= "3.9", and
    # any marker that ORs an extra with an otherwise-unconditional check,
    # e.g. `extra == "test" or python_version < "3.8"`, without needing any
    # extra to be active.
    if req.marker.evaluate():
        return True
    extras = extract_extras(req.marker)
    if not extras:
        return False
    active_extras = [
        extra for extra in extras
        if is_extra_active(extra, include_extras, exclude_extras)
    ]
    return any(
        req.marker.evaluate({"extra": extra}) for extra in active_extras
    )


def excluded_by_extras(req, include_extras, exclude_extras):
    """Check whether a requirement is skipped solely because none of its
    extras are active, as opposed to some other unmet environment marker."""
    if not req.marker:
        return False
    extras = extract_extras(req.marker)
    return bool(extras) and not any(
        is_extra_active(extra, include_extras, exclude_extras) for extra in extras
    )


def check_packaging_available():
    """Check that python-packaging is importable.

    Invoke it only if there is something to check, so that python-packaging is
    injected only when needed."""
    try:
        import packaging  # noqa: F401
        return True
    except ImportError:
        print(
            "The 'python-packaging' package is required but not available.\n"
            "Please add it in your profile or native-inputs of the package."
        )
        return False


# https://packaging.python.org/en/latest/specifications/core-metadata/#requires-dist-multiple-use
def check_requirements(
        requires, version_type="major+minor+patch",
        include_extras=(), exclude_extras=(), strict=False,
        propagated_names=frozenset()
):
    """Check if distribution requirements are satisfied."""
    if version_type == "skip":
        print("Skipping requirement checks (--type=skip).")
        return True
    if not requires:
        print("No requirements to verify.")
        return True
    else:
        print(f"Found requirements {requires} to check.")
        if not check_packaging_available():
            return False
        from packaging.requirements import Requirement
        from packaging.utils import canonicalize_name

        propagated_names = {canonicalize_name(name) for name in propagated_names}
        reqs = list(map(Requirement, requires))
        applies = [
            requirement_applies(req, include_extras, exclude_extras)
            for req in reqs
        ]
        print("...checking requirements: ", end="")

        # A package can be listed more than once, e.g. required
        # unconditionally and again under an extra, or under two extras of
        # which only one is active. First pass: check every requirement
        # that actually applies, and remember which names were thereby
        # validated...
        validated_names = set()
        results = []
        for req, req_applies in zip(reqs, applies):
            if req_applies:
                result = check_requirement(
                    req, version_type, include_extras, exclude_extras,
                    strict, propagated_names
                )
                if result:
                    validated_names.add(canonicalize_name(req.name))
                results.append(result)
        # ...second pass: check the requirements that don't apply, passing
        # along validated_names so that an excluded-extra occurrence of an
        # already-validated name is recognized as already satisfied rather
        # than flagged as a leak.
        for req, req_applies in zip(reqs, applies):
            if not req_applies:
                results.append(check_requirement(
                    req, version_type, include_extras, exclude_extras,
                    strict, propagated_names, validated_names
                ))
        return all(results)


def check_requirement(
        req, version_type="major+minor+patch",
        include_extras=(), exclude_extras=(), strict=False,
        propagated_names=frozenset(), validated_names=frozenset()
):
    """Check if a single requirement is correct."""
    from packaging.specifiers import SpecifierSet
    from packaging.utils import canonicalize_name
    from packaging.version import Version
    if not requirement_applies(req, include_extras, exclude_extras):
        # Flag it as a leak only if it's unmet solely because its extra is
        # excluded (not some other marker) and it's actually propagated by
        # us: something merely importable in the build environment (e.g.
        # brought in by a native test/build-tool input) is not part of the
        # runtime closure and doesn't indicate a real leak...
        if (strict and excluded_by_extras(req, include_extras, exclude_extras)
                and canonicalize_name(req.name) in propagated_names
                # ...and skip names already validated by another, active
                # requirement: this occurrence is then a harmless duplicate,
                # not a leak through the excluded extra.
                and canonicalize_name(req.name) not in validated_names):
            print(
                f"ERROR: '{req.name}' is installed but guarded by an "
                f"excluded extra ({req.marker})."
            )
            return False
        print(f"Skipping '{req.name}' (marker not satisfied: {req.marker}).")
        return True
    try:
        # Get the installed package
        installed_dist = metadata.distribution(req.name)
        installed_version = Version(installed_dist.version)

        if version_type == "major+minor+patch":
            specifier, version = req.specifier, installed_version
        else:
            specifier = SpecifierSet(",".join(
                str(truncate_specifier(spec, version_type))
                for spec in req.specifier
            ))
            version = truncate_version(installed_version, version_type)

        # Check if version satisfies the requirement
        if not specifier.contains(version):
            print(
                f"ERROR: Package '{req.name}' version {installed_version} "
                f"does not satisfy {req.specifier}"
            )
            return False
        print("OK")
        return True
    except metadata.PackageNotFoundError:
        print(f"ERROR: Required package '{req.name}' not found")
        return False


def check_propagated_inputs(
        dist, propagated_names, include_extras=(), exclude_extras=(),
        strict=False
):
    """Warn (or fail, if strict) about propagated inputs that DIST does not
    actually require, e.g. because a requirement was dropped on update."""
    if not propagated_names:
        print("No propagated inputs to verify.")
        return True
    if not check_packaging_available():
        return False
    from packaging.requirements import Requirement
    from packaging.utils import canonicalize_name
    required = {
        canonicalize_name(req.name)
        for req in map(Requirement, dist.requires or [])
        if requirement_applies(req, include_extras, exclude_extras)
    }
    propagated_names = {canonicalize_name(name) for name in propagated_names}
    unwanted = propagated_names - required - {canonicalize_name(dist.name)}
    for name in sorted(unwanted):
        print(
            f"WARNING: '{name}' is propagated but not required by "
            f"'{dist.name}'."
        )
    return not (strict and unwanted)


def try_load_module(module_name):
    """Attempt to load a module, returns True if successful"""
    if PathFinder.find_spec(module_name) is None:
        # Ignore unavailable modules, often C modules, which were not
        # installed at the top-level. Cannot use ModuleNotFoundError,
        # because it is raised by failed imports too.
        print(f"...skipping unavailable module {module_name}")
        return True

    try:
        print(f"...trying to load module {module_name}: ", end="")
        importlib.import_module(module_name)
        print("OK")
        return True
    except Exception:
        print("ERROR: ")
        traceback.print_exc(file=sys.stdout)
        return False


def try_load_script_endpoint(ep):
    """Attempt to load a script endpoint, returns True if successful"""
    try:
        print(f"...trying to load endpoint {ep.group} {ep.name}: ", end="")
        ep.load()
        print("OK")
        return True
    except Exception:
        print("ERROR:")
        traceback.print_exc(file=sys.stdout)
        return False


def find_top_level_modules(modules):
    """Check the presence of at least a top-level module."""
    if modules is None:
        print("ERROR: cannot determine top-level modules")
        return False
    return True


def check_distribution(
        pair, version_type="major+minor+patch",
        include_extras=(), exclude_extras=(), strict=False,
        propagated_names=frozenset(), strict_propagated_inputs=False
):
    """
    Validate the current distribution.

    The distribution is a pair of (distribution, list of top level modules).
    """
    dist, top_level_modules = pair
    print(f"validating {dist.name}")
    status = all((
        check_requirements(
            dist.requires, version_type, include_extras, exclude_extras, strict,
            propagated_names
        ),
        find_top_level_modules(top_level_modules),
        all(map(try_load_module, top_level_modules)),
        all(try_load_script_endpoint(ep) for ep in dist.entry_points
            if ep.group in ("console_scripts", "gui_scripts")),
        check_propagated_inputs(
            dist, propagated_names, include_extras, exclude_extras,
            strict_propagated_inputs
        ),
    ))
    print(f"{'PASSED' if status else 'FAILED'}: {dist.name}\n")
    return status


def comma_separated(value):
    """Parse a comma-separated list, e.g. "a,b,c" -> ["a", "b", "c"]."""
    return [v.strip() for v in value.split(",") if v.strip()]


def colon_separated(value):
    """Parse a colon-separated list, e.g. "a:b:c" -> ["a", "b", "c"]."""
    return [v.strip() for v in value.split(":") if v.strip()]


def parse_args():
    parser = argparse.ArgumentParser(
        description="Sanity-check an installed Python distribution."
    )
    parser.add_argument("path", help="Path to the site-packages directory.")
    parser.add_argument(
        "--type",
        dest="version_type",
        choices=("skip", "major", "major+minor", "major+minor+patch"),
        default="major+minor+patch",
        help=(
            "Strictness level used when checking a distribution's "
            "requirements, to lower packaging maintenance cost on some "
            "packages: 'skip' disables requirement checks entirely; "
            "'major' and 'major+minor' only compare those version components; "
            " 'major+minor+patch' checks the full version specifier."
        ),
    )
    parser.add_argument(
        "--include-extras",
        dest="include_extras",
        type=comma_separated,
        default=[],
        metavar="EXTRA,...",
        help=(
            "Comma-separated extras to check even if excluded via "
            "--exclude-extras."
        ),
    )
    parser.add_argument(
        "--exclude-extras",
        dest="exclude_extras",
        type=comma_separated,
        default=[],
        metavar="EXTRA,...",
        help=("Comma-separated extras to skip."),
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help=(
            "Fail if a requirement guarded by an excluded extra is "
            "nonetheless installed, instead of silently skipping it."
        ),
    )
    parser.add_argument(
        "--propagated-paths",
        dest="propagated_paths",
        type=colon_separated,
        default=[],
        metavar="PATH:...",
        help=(
            "Colon-separated site-packages paths of this package's "
            "propagated inputs, used to warn (or fail, with "
            "--strict-inputs) about inputs that are propagated "
            "but not actually required."
        ),
    )
    parser.add_argument(
        "--strict-inputs",
        dest="strict_propagated_inputs",
        action="store_true",
        help=(
            "Fail if a propagated input (see --propagated-paths) is not "
            "required by this distribution, instead of just warning."
        ),
    )
    return parser.parse_args()


def main():
    args = parse_args()
    path = args.path

    if os.path.exists(path):
        # Add the path to sys.path if not already there
        if path not in sys.path:
            sys.path.insert(0, path)

        distributions = find_distributions_in_path(path)
        if distributions:
            print(f"Found distributions in {path}.")
        else:
            print(f"ERROR: No distributions found in {path}")
            print("Make sure the path contains .dist-info or .egg-info directories.")
            sys.exit(1)
        propagated_names = collect_propagated_names(args.propagated_paths)
        sys.exit(not all(
            check_distribution(
                pair, args.version_type,
                args.include_extras, args.exclude_extras, args.strict,
                propagated_names, args.strict_propagated_inputs
            ) for pair in distributions
        ))
    else:
        print("ERROR: No site-packages found for this package!")
        sys.exit(1)


if __name__ == '__main__':
    main()
