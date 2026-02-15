#!/bin/bash

# В GENTOO_MIRRORS указан путь до distfiles, а не distfiles.
IPFS_PUB_KEY="portage"
IPFS_PUB_DIR="/${IPFS_PUB_KEY}"

IPFS_DIR="${IPFS_PUB_DIR}/distfiles"
DIRS=("${HOME}${IPFS_DIR}" "${HOME}/www-files/gentoo")
# Ограничено kubo.
CHUNK_MAX=1048576

echo "### Files: find"
mapfile -t files < <(
	find -L "${DIRS[@]}" \
		-maxdepth 3 \
		-type f \
		-not \( \
			-path '*/[@.]*' \
			-o -iname '*.__download__*' \
			-o -iname '*fail*' \
		\) \
)

# TODO: progress

f_count=${#files[@]}
echo "## Files: Found $f_count new"
if [[ $f_count -gt 0 ]]; then
	mapfile -t files < <(printf '%s\n' "${files[@]}" | shuf)
fi

for f in "${files[@]}"; do
	filename=${f##*/}

	echo -e "## File: #$f_count ${f}"

	f_size=$(stat -c %s "${f}")
	if [ $f_size -le $CHUNK_MAX ]; then
		# SHA512
		hash_type="sha2-512"
		mfs_dir="${IPFS_DIR}/ipfs-$hash_type/distfiles"
		mfs_path="${mfs_dir}/${filename}"
		read hash _ < <(sha512sum ${f})
		hex="f01551340${hash}"
		target_cid=$(ipfs cid format -v 1 -b base32 "$hex")
		cid_expected_sha512=$target_cid
		cid_in_mfs=$(ipfs files stat --hash "${mfs_path}" 2>/dev/null)

		if [[ "$cid_in_mfs" != "$target_cid" ]]; then
			#ipfs dht provide $CID_IN_MFS
		#else
			echo -e "# Файл ${mfs_path} не найден или CID не совпадает.\nhash type: $hash_type\nhash: $hash\ncid_pre: $target_cid\ncid_mfs: $cid_in_mfs"
			#if [[ ! -z "${cid_in_mfs}" ]]; then
				#ipfs files rm "${mfs_path}"
			#fi
			ipfs add ${f} --chunker=size-$CHUNK_MAX --progress=true --pin=false --nocopy=true --hash $hash_type --to-files "${mfs_dir}/"
			#ipfs routing provide $(ipfs files stat --hash "${mfs_path}")
		fi

		# BLAKE2B
		hash_type="blake2b-512"
		mfs_dir="${IPFS_DIR}/ipfs-$hash_type/distfiles"
		mfs_path="${mfs_dir}/${filename}"
		read hash _ < <(b2sum ${f})
		hex="f0155c0e40240${hash}"
		target_cid=$(ipfs cid format -v 1 -b base32 "$hex")
		cid_expected_blake2b=$target_cid
		cid_in_mfs=$(ipfs files stat --hash "${mfs_path}" 2>/dev/null)

		if [[ "$cid_in_mfs" != "$target_cid" ]]; then
			#ipfs routing provide $cid_in_mfs
		#else
			echo -e "# Файл ${mfs_path} не найден или CID не совпадает.\nhash type: $hash_type\nhash: $hash\ncid_pre: $target_cid\ncid_mfs: $cid_in_mfs"
			#if [[ ! -z "${cid_in_mfs}" ]]; then
				#ipfs files rm "${mfs_path}"
			#fi
			ipfs add ${f} --chunker=size-${CHUNK_MAX} --progress=true --pin=false --nocopy=true --hash $hash_type --to-files "${mfs_dir}/"
			#ipfs routing provide $(ipfs files stat --hash "${mfs_path}")

		fi
	fi

	# default
	hash_type="default"
	mfs_dir="${IPFS_DIR}/"
	mfs_path="${mfs_dir}${filename}"
	cid_in_mfs=$(ipfs files stat --hash "${mfs_path}" 2>/dev/null)

	if [[ -z "${cid_in_mfs}" ]]; then
		echo -e "# Файл ${mfs_path} не найден.\nhash type: $hash_type"
		ipfs add ${f} --progress=true --pin=false --nocopy=true --to-files "${mfs_path}"
	#else
		#ipfs dht provide $CID_IN_MFS
	fi
	((f_count--))
done

echo "###"
# publish ipns
key=$(ipfs key list | grep ${IPFS_PUB_KEY})
if [[ -z "${key}" ]]; then
	#ipfs key gen ${IPFS_PUB_KEY}
	echo "## IPNS: no key"
else
	hash=$(ipfs files stat --hash ${IPFS_PUB_DIR})
	if [[ ! -z "${hash}" ]]; then
		echo "## IPNS: publish"
		ipfs name publish --key=${IPFS_PUB_KEY} /ipfs/${hash}
	fi
fi
