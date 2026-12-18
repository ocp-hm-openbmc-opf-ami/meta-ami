# Sets the partition labels and sizes (KB) for the AST2700 eMMC User Data Area image.
# The image has kernel-a/b boot partitions, rofs-a/b root filesystems, one shared rwfs partition, and a staging partition.
# Partition order on the eMMC:
# +----------+----------+--------+--------+------+---------+
# | kernel-a | kernel-b | rofs-a | rofs-b | rwfs | staging |
# +----------+----------+--------+--------+------+---------+

# Kernel image partitions
SW_EMMC_KERNEL_A_PARTITION_LABEL = "kernel-a"
SW_EMMC_KERNEL_A_PARTITION_SIZE_KB = "24576"
SW_EMMC_KERNEL_B_PARTITION_LABEL = "kernel-b"
SW_EMMC_KERNEL_B_PARTITION_SIZE_KB = "24576"

# ROFS partitions
SW_EMMC_ROFS_A_PARTITION_LABEL = "rofs-a"
SW_EMMC_ROFS_A_PARTITION_SIZE_KB = "307200"
SW_EMMC_ROFS_B_PARTITION_LABEL = "rofs-b"
SW_EMMC_ROFS_B_PARTITION_SIZE_KB = "307200"

# RWFS partition
SW_EMMC_RWFS_PARTITION_LABEL = "rwfs"
SW_EMMC_RWFS_PARTITION_SIZE_KB = "16384"

# Staging partition
SW_EMMC_STAGING_PARTITION_LABEL = "staging"
SW_EMMC_STAGING_PARTITION_SIZE_KB = "358400"