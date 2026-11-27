archlinux-gtk3:
	# Download or update package sources
	if [ -d $@ ]; then cd $@ && git pull; else git clone https://gitlab.archlinux.org/archlinux/packaging/packages/gtk3.git --depth=1 --single-branch $@; fi
	# Copy patch
	cp -l gtk3_unit_scale.patch $@/
	# Update PKGBUILD
	awk -f pkgbuild-patch.awk archlinux-gtk3/PKGBUILD gtk3_unit_scale.patch > archlinux-gtk3/PKGBUILD-unit-scale
	# Install build dependencies, build and install
	cd $@ && makepkg --syncdeps --install -p PKGBUILD-unit-scale

archlinux-gtk4:
	# Download or update package sources
	if [ -d $@ ]; then cd $@ && git pull; else git clone https://gitlab.archlinux.org/archlinux/packaging/packages/gtk4.git --depth=1 --single-branch $@; fi
	# Copy patch
	cp -l gtk4_unit_scale.patch $@/
	# Update PKGBUILD
	awk -f pkgbuild-patch.awk archlinux-gtk4/PKGBUILD gtk4_unit_scale.patch > archlinux-gtk4/PKGBUILD-unit-scale
	# Install build dependencies, build and install
	cd $@ && makepkg --syncdeps --install -p PKGBUILD-unit-scale

archlinux-gnome-shell:
	# Download or update package sources
	if [ -d $@ ]; then cd $@ && git pull; else git clone https://gitlab.archlinux.org/archlinux/packaging/packages/gnome-shell.git --depth=1 --single-branch $@; fi
	# Copy patch
	cp -l gnome-shell_unit_scale.patch $@/
	# Update PKGBUILD
	awk -f pkgbuild-patch.awk archlinux-gnome-shell/PKGBUILD gnome-shell_unit_scale.patch > archlinux-gnome-shell/PKGBUILD-unit-scale
	# Install build dependencies, build and install
	cd $@ && makepkg --syncdeps --install -p PKGBUILD-unit-scale

FEDORA_PACKAGES = gtk3 gtk4 gnome-shell

# Direct build: build dependencies are installed on the host
$(FEDORA_PACKAGES:%=fedora-%): fedora-%:
	# Download package sources
	dnf download --source $*
	# Install package sources
	rpm -ivh $*-*.src.rpm
	# Install build dependencies
	sudo dnf builddep $*
	# Copy patch
	cp $*_unit_scale.patch ~/rpmbuild/SOURCES/
	# Update spec
	sh spec-patch.sh ~/rpmbuild/SPECS/$*.spec $*_unit_scale.patch
	# Build package
	rpmbuild -bb ~/rpmbuild/SPECS/$*.spec
	# These packages have been built
	@find ~/rpmbuild/RPMS/ -name '$*-*.unit_scale.*'

# Mock build: build in a clean chroot, unaffected by the packages installed on
# the host (e.g. gnome-shell needs gtk3-devel, which conflicts with a patched gtk3)
$(FEDORA_PACKAGES:%=fedora-mock-%): fedora-mock-%:
	# Download package sources
	rm -rf $@
	dnf download --source --destdir=$@ $*
	# Install package sources
	rpm -ivh --define "_topdir $(CURDIR)/$@" $@/$*-*.src.rpm
	# Copy patch
	cp $*_unit_scale.patch $@/SOURCES/
	# Update spec
	sh spec-patch.sh $@/SPECS/$*.spec $*_unit_scale.patch
	# Build source package
	rpmbuild -bs --define "_topdir $(CURDIR)/$@" $@/SPECS/$*.spec
	# Build package
	mock --resultdir=$@/RPMS --rebuild $@/SRPMS/$*-*.src.rpm
	# These packages have been built
	@find $@/RPMS/ -name '$*-*.unit_scale.*.rpm' ! -name '*.src.rpm'

fedora-revert:
	# Revert packages to upstraem versions
	sudo dnf downgrade  gtk3 gtk4 gnome-shell gnome-shell-common --allowerasing --allow-vendor-change

.PHONY: archlinux-gtk3 archlinux-gtk4 archlinux-gnome-shell fedora-revert \
	$(FEDORA_PACKAGES:%=fedora-%) $(FEDORA_PACKAGES:%=fedora-mock-%)
