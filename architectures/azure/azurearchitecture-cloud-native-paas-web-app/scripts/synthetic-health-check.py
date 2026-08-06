"""Synthetic health check and transaction verification via Front Door.

Usage:
    locust -f scripts/synthetic-health-check.py --host https://app.contoso.com
    locust -f scripts/synthetic-health-check.py --host https://<front-door-endpoint>.azurefd.net
"""

from locust import HttpUser, task, between
import json


class HealthCheckUser(HttpUser):
    wait_time = between(1, 3)

    def on_start(self):
        """Verify the service is reachable before running transactions."""
        response = self.client.get("/health/ready")
        if response.status_code != 200:
            self.environment.runner.quit()
            raise Exception(f"Health check failed: {response.status_code}")

    @task(10)
    def health_endpoint(self):
        """GET /health/ready — verify liveness probe responds 200."""
        with self.client.get(
            "/health/ready",
            headers={"Accept": "application/json"},
            name="/health/ready",
            catch_response=True,
        ) as response:
            if response.status_code != 200:
                response.failure(f"Expected 200, got {response.status_code}")

    @task(5)
    def create_profile(self):
        """POST /api/profiles — synthetic user creation."""
        payload = {
            "userId": f"synth-{self.environment.runner.user_count}-{hash(self)}",
            "displayName": "Synthetic User",
            "preferences": {"language": "en", "theme": "dark"},
        }
        with self.client.post(
            "/api/profiles",
            json=payload,
            name="/api/profiles POST",
            catch_response=True,
        ) as response:
            if response.status_code == 401:
                response.success()
            elif response.status_code == 201:
                response.success()
            else:
                response.failure(f"Unexpected status: {response.status_code}")

    @task(3)
    def get_profile(self):
        """GET /api/profiles/{id} — retrieve a synthetic user."""
        test_id = f"smoke-{hash(self) % 1000}"
        with self.client.get(
            f"/api/profiles/{test_id}",
            name="/api/profiles GET",
            catch_response=True,
        ) as response:
            if response.status_code in (200, 401, 404):
                response.success()
            else:
                response.failure(f"Unexpected status: {response.status_code}")

    @task(2)
    def delete_profile(self):
        """DELETE /api/profiles/{id} — remove synthetic test data."""
        test_id = f"synth-cleanup-{hash(self) % 100}"
        with self.client.delete(
            f"/api/profiles/{test_id}",
            name="/api/profiles DELETE",
            catch_response=True,
        ) as response:
            if response.status_code in (200, 204, 401, 404):
                response.success()
            else:
                response.failure(f"Unexpected status: {response.status_code}")