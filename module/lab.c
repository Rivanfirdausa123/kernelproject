// SPDX-License-Identifier: GPL-2.0
/*
 * A small module to practise kernel debugging on.
 *
 * It creates /proc/lab. Writing a number to the file counts the steps the
 * Collatz sequence needs to reach 1 from that number, reading it shows the
 * last result:
 *
 *   # echo 27 > /proc/lab
 *   # cat /proc/lab
 *   collatz(27) = 111 steps
 *
 * collatz_steps() is kept out of line so there is always a real function to
 * put a breakpoint on and step through.
 */

#define pr_fmt(fmt) KBUILD_MODNAME ": " fmt

#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/proc_fs.h>
#include <linux/seq_file.h>
#include <linux/uaccess.h>

/* Keeps 3n + 1 well inside 64 bits for every input that is accepted. */
#define LAB_MAX_INPUT	1000000000UL

static DEFINE_MUTEX(lab_lock);
static unsigned long last_input;
static unsigned int last_steps;
static struct proc_dir_entry *lab_entry;

static noinline unsigned int collatz_steps(unsigned long n)
{
	unsigned int steps = 0;

	while (n > 1) {
		if (n & 1)
			n = 3 * n + 1;
		else
			n /= 2;
		steps++;
	}

	return steps;
}

static int lab_show(struct seq_file *m, void *v)
{
	mutex_lock(&lab_lock);
	if (last_input)
		seq_printf(m, "collatz(%lu) = %u steps\n", last_input, last_steps);
	else
		seq_puts(m, "write a number to this file first\n");
	mutex_unlock(&lab_lock);

	return 0;
}

static int lab_open(struct inode *inode, struct file *file)
{
	return single_open(file, lab_show, NULL);
}

static ssize_t lab_write(struct file *file, const char __user *buf,
			 size_t count, loff_t *ppos)
{
	unsigned long n;
	int ret;

	ret = kstrtoul_from_user(buf, count, 0, &n);
	if (ret)
		return ret;
	if (n == 0 || n > LAB_MAX_INPUT)
		return -ERANGE;

	mutex_lock(&lab_lock);
	last_input = n;
	last_steps = collatz_steps(n);
	mutex_unlock(&lab_lock);

	pr_info("collatz(%lu) = %u steps\n", n, last_steps);

	return count;
}

static const struct proc_ops lab_proc_ops = {
	.proc_open	= lab_open,
	.proc_read	= seq_read,
	.proc_lseek	= seq_lseek,
	.proc_write	= lab_write,
	.proc_release	= single_release,
};

/*
 * lab_init() and lab_exit() are deliberately not marked __init and __exit.
 * lx-symbols only tells gdb where .text and the data sections of a module
 * are, so code in .init.text or .exit.text would show up under the wrong
 * function names while debugging.
 */
static int lab_init(void)
{
	lab_entry = proc_create("lab", 0644, NULL, &lab_proc_ops);
	if (!lab_entry)
		return -ENOMEM;

	pr_info("ready, write a number to /proc/lab\n");

	return 0;
}

static void lab_exit(void)
{
	proc_remove(lab_entry);
}

module_init(lab_init);
module_exit(lab_exit);

MODULE_DESCRIPTION("Collatz step counter behind /proc/lab, a debugging target");
MODULE_LICENSE("GPL");
