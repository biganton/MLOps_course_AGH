from locust import LoadTestShape


class ThreeThenTwenty(LoadTestShape):
    # 3 users for 5 minutes, then 20 users (1 new user per second) for 10 minutes
    def tick(self):
        t = self.get_run_time()
        if t < 300:
            return 3, 3
        if t < 900:
            return 20, 1
        return None
