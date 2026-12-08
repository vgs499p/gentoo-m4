# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake

DESCRIPTION="LZFSE compression library (reads Apple firmware images)"
HOMEPAGE="https://github.com/lzfse/lzfse"
SRC_URI="https://github.com/lzfse/lzfse/archive/refs/tags/${P}.tar.gz"
S="${WORKDIR}/${PN}-${P}"

LICENSE="BSD"
SLOT="0"
KEYWORDS="arm64"
RESTRICT="test"

src_prepare() {
	sed -i -E 's/cmake_minimum_required *\([^)]*\)/cmake_minimum_required(VERSION 3.10)/I' CMakeLists.txt || die
	cmake_src_prepare
}
