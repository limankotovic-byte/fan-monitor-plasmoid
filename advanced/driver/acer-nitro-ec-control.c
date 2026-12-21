// SPDX-License-Identifier: GPL-2.0
/*
 * AN515-44 hwmon subset of the OrnelasD-Rogers acer-nitro-ec driver.
 * Upstream source reviewed at df8a1397c90c595a8bb8096693a98fdd617aac4b.
 * This downstream copy is intentionally limited to AN515-44 fan/temperature
 * monitoring and bounded fan controls. The desktop talks to it through a
 * root service that validates mode and speed values; it never runs as root.
 */

#define DRIVER_NAME "acer-nitro-ec-control"

#include <linux/acpi.h>
#include <linux/dmi.h>
#include <linux/hwmon.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/platform_device.h>

struct nitro_ec_data {
	struct device *hwmon_dev;
};

#define CPU_AUTO_MODE   0x04
#define CPU_MANUAL_MODE 0x0c
#define CPU_TURBO_MODE  0x08
#define GPU_AUTO_MODE   0x10
#define GPU_MANUAL_MODE 0x30
#define GPU_TURBO_MODE  0x20

static const u8 cpu_mode_reg = 0x22;
static const u8 cpu_speed_reg = 0x37;
static const u8 gpu_mode_reg = 0x21;
static const u8 gpu_speed_reg = 0x3a;

static int nitro_ec_read_fan(int channel, long *rpm)
{
	u8 low, high;
	u8 low_reg = channel == 0 ? 0x13 : 0x15;
	u8 high_reg = channel == 0 ? 0x14 : 0x16;
	int ret;

	ret = ec_read(low_reg, &low);
	if (ret)
		return ret;
	ret = ec_read(high_reg, &high);
	if (ret)
		return ret;

	if (low == 0xff && high == 0xff)
		return -EIO;

	*rpm = ((long)high << 8) | low;
	return 0;
}

static int nitro_ec_read_temperature(int channel, long *temperature)
{
	u8 raw;
	u8 reg;
	int ret;

	switch (channel) {
	case 0: reg = 0xb0; break; /* CPU */
	case 1: reg = 0xb4; break; /* GPU */
	case 2: reg = 0xb0; break; /* EC system channel per source map */
	default: return -EOPNOTSUPP;
	}
	ret = ec_read(reg, &raw);
	if (ret)
		return ret;
	if (raw == 0xff)
		return -EIO;
	*temperature = (long)raw * 1000;
	return 0;
}

static umode_t nitro_hwmon_is_visible(const void *drvdata,
				      enum hwmon_sensor_types type,
				      u32 attr, int channel)
{
	if (type == hwmon_fan && attr == hwmon_fan_input && channel < 2)
		return 0444;
	if (type == hwmon_pwm && channel < 2)
		return 0644;
	if (type == hwmon_temp && attr == hwmon_temp_input && channel < 3)
		return 0444;
	return 0;
}

static int nitro_hwmon_read(struct device *dev, enum hwmon_sensor_types type,
			    u32 attr, int channel, long *val)
{
	if (channel < 0)
		return -EOPNOTSUPP;
	if (type == hwmon_fan && attr == hwmon_fan_input && channel < 2)
		return nitro_ec_read_fan(channel, val);
	if (type == hwmon_temp && attr == hwmon_temp_input && channel < 3)
		return nitro_ec_read_temperature(channel, val);
	if (type == hwmon_pwm && channel < 2) {
		u8 raw;
		u8 reg;
		int ret;

		if (attr == hwmon_pwm_input)
			reg = channel == 0 ? cpu_speed_reg : gpu_speed_reg;
		else if (attr == hwmon_pwm_enable)
			reg = channel == 0 ? cpu_mode_reg : gpu_mode_reg;
		else
			return -EOPNOTSUPP;
		ret = ec_read(reg, &raw);
		if (ret)
			return ret;
		if (attr == hwmon_pwm_input)
			*val = (long)raw * 255 / 100;
		else if (channel == 0)
			*val = raw == CPU_TURBO_MODE ? 0 : raw == CPU_MANUAL_MODE ? 1 : 2;
		else
			*val = raw == GPU_TURBO_MODE ? 0 : raw == GPU_MANUAL_MODE ? 1 : 2;
		return 0;
	}
	return -EOPNOTSUPP;
}

static int nitro_hwmon_write(struct device *dev, enum hwmon_sensor_types type,
			     u32 attr, int channel, long val)
{
	u8 reg, raw;

	if (type != hwmon_pwm || channel < 0 || channel > 1)
		return -EOPNOTSUPP;
	if (attr == hwmon_pwm_input) {
		if (val < 0 || val > 255)
			return -EINVAL;
		reg = channel == 0 ? cpu_speed_reg : gpu_speed_reg;
		raw = (u8)(val * 100 / 255);
	} else if (attr == hwmon_pwm_enable) {
		if (val < 0 || val > 2)
			return -EINVAL;
		reg = channel == 0 ? cpu_mode_reg : gpu_mode_reg;
		if (channel == 0)
			raw = val == 0 ? CPU_TURBO_MODE : val == 1 ? CPU_MANUAL_MODE : CPU_AUTO_MODE;
		else
			raw = val == 0 ? GPU_TURBO_MODE : val == 1 ? GPU_MANUAL_MODE : GPU_AUTO_MODE;
	} else {
		return -EOPNOTSUPP;
	}
	return ec_write(reg, raw);
}

static const struct hwmon_channel_info * const nitro_hwmon_info[] = {
	HWMON_CHANNEL_INFO(fan, HWMON_F_INPUT, HWMON_F_INPUT),
	HWMON_CHANNEL_INFO(pwm, HWMON_PWM_INPUT | HWMON_PWM_ENABLE,
			   HWMON_PWM_INPUT | HWMON_PWM_ENABLE),
	HWMON_CHANNEL_INFO(temp, HWMON_T_INPUT, HWMON_T_INPUT, HWMON_T_INPUT),
	NULL
};

static const struct hwmon_ops nitro_hwmon_ops = {
	.is_visible = nitro_hwmon_is_visible,
	.read = nitro_hwmon_read,
	.write = nitro_hwmon_write,
};

static const struct hwmon_chip_info nitro_chip_info = {
	.ops = &nitro_hwmon_ops,
	.info = nitro_hwmon_info,
};

static int nitro_ec_probe(struct platform_device *pdev)
{
	struct nitro_ec_data *data;

	data = devm_kzalloc(&pdev->dev, sizeof(*data), GFP_KERNEL);
	if (!data)
		return -ENOMEM;

	platform_set_drvdata(pdev, data);
	data->hwmon_dev = devm_hwmon_device_register_with_info(
		&pdev->dev, "acer_nitro_ec", data, &nitro_chip_info, NULL);
	if (IS_ERR(data->hwmon_dev))
		return PTR_ERR(data->hwmon_dev);

	dev_info(&pdev->dev, "CPU/GPU fan and temperature hwmon registered\n");
	return 0;
}

static struct platform_driver nitro_ec_driver = {
	.probe = nitro_ec_probe,
	.driver = { .name = DRIVER_NAME },
};

static struct platform_device *nitro_pdev;

static int __init nitro_ec_init(void)
{
	const char *model = dmi_get_system_info(DMI_PRODUCT_NAME);
	int ret;

	if (!model || !strstr(model, "AN515-44")) {
		pr_info(DRIVER_NAME ": unsupported model '%s'; refusing to load\n",
			model ? model : "unknown");
		return -ENODEV;
	}

	ret = platform_driver_register(&nitro_ec_driver);
	if (ret)
		return ret;

	nitro_pdev = platform_device_register_simple(DRIVER_NAME,
						     PLATFORM_DEVID_NONE,
						     NULL, 0);
	if (IS_ERR(nitro_pdev)) {
		ret = PTR_ERR(nitro_pdev);
		platform_driver_unregister(&nitro_ec_driver);
		return ret;
	}

	return 0;
}

static void __exit nitro_ec_exit(void)
{
	platform_device_unregister(nitro_pdev);
	platform_driver_unregister(&nitro_ec_driver);
}

module_init(nitro_ec_init);
module_exit(nitro_ec_exit);

MODULE_AUTHOR("OrnelasD-Rogers acer-nitro-ec contributors; downstream adaptation by sexol123");
MODULE_DESCRIPTION("Acer Nitro AN515-44 fan/temperature hwmon driver for the control service");
MODULE_LICENSE("GPL");
