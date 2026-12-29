import { DurableObject } from "cloudflare:workers";
import { runCheck } from "./monitor.js";

export default {
  async scheduled(controller, env) {
    const monitor = env.UPTIME.getByName("harukoto-api");
    const result = await monitor.check(controller.scheduledTime);
    console.info("HaruKoto uptime check", result);
    if (result.deliveryError) throw new Error("Discord delivery pending retry");
  },
};

export class UptimeMonitor extends DurableObject {
  async check(scheduledTime) {
    return this.ctx.blockConcurrencyWhile(() =>
      runCheck(this.ctx.storage, this.env, scheduledTime),
    );
  }
}
