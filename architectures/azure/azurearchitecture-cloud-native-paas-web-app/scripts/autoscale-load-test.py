"""Autoscale load test — ramps traffic to trigger App Service scale-out rules.

Usage:
    locust -f scripts/autoscale-load-test.py --host https://<front-door-endpoint>.azurefd.net \\
           --users 500 --spawn-rate 10 --run-time 30m --headless \\
           --csv results/autoscale-report

Scale-out trigger (from plan): CPU >75% for 5 min, add 2 instances.
Scale-in trigger: CPU <25% for 15 min, remove 1 instance.

Monitor during test:
  - App Service Metrics: CPU %, HTTP Queue Length, Instance Count
  - Cosmos DB: Normalized RU Consumption, 429 Rate
  - Front Door: Origin Health
"""

from locust import HttpUser, task, between
import random
import json


class AutoscaleLoadUser(HttpUser):
    wait_time = between(0.5, 2)

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.user_id = f"load-{random.randint(1, 100000)}"

    @task(8)
    def read_profile(self):
        """Read-heavy workload to stress Cosmos DB read path."""
        with self.client.get(
            f"/api/profiles/{self.user_id}",
            name="GET /api/profiles/{id}",
            catch_response=True,
        ) as response:
            if response.status_code in (200, 404, 401):
                response.success()
            elif response.status_code == 429:
                response.failure("Rate limited (429)")
            elif response.status_code >= 500:
                response.failure(f"Server error ({response.status_code})")

    @task(3)
    def update_profile(self):
        """Write-heavy workload to stress Cosmos DB write path."""
        payload = {
            "displayName": f"Load User {self.user_id}",
            "preferences": {
                "theme": random.choice(["light", "dark"]),
                "language": random.choice(["en", "fr", "de", "ja"]),
            },
        }
        with self.client.put(
            f"/api/profiles/{self.user_id}",
            json=payload,
            name="PUT /api/profiles/{id}",
            catch_response=True,
        ) as response:
            if response.status_code in (200, 201, 401):
                response.success()
            elif response.status_code == 429:
                response.failure("Rate limited (429)")
            elif response.status_code >= 500:
                response.failure(f"Server error ({response.status_code})")

    @task(1)
    def create_profile(self):
        """Profile creation with outbox event publication."""
        payload = {
            "userId": f"load-create-{random.randint(1, 1000000)}",
            "displayName": "New Load User",
            "preferences": {"language": "en", "theme": "light"},
        }
        with self.client.post(
            "/api/profiles",
            json=payload,
            name="POST /api/profiles",
            catch_response=True,
        ) as response:
            if response.status_code in (200, 201, 401):
                response.success()
            elif response.status_code == 429:
                response.failure("Rate limited (429)")
            elif response.status_code >= 500:
                response.failure(f"Server error ({response.status_code})")

    @task(1)
    def health_endpoint(self):
        """Health probes consume a small fraction of capacity."""
        with self.client.get(
            "/health/ready",
            name="GET /health/ready",
            catch_response=True,
        ) as response:
            if response.status_code != 200:
                response.failure(f"Health check failed: {response.status_code}")