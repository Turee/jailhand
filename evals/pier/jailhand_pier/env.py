"""DockerEnvironment that adds security_opt: seccomp=unconfined to the main service,
so bwrap/srt can create user namespaces inside the task container."""
import json
from pier.environments.docker.docker import DockerEnvironment


class JailhandDockerEnvironment(DockerEnvironment):
    @property
    def _docker_compose_paths(self):
        paths = list(super()._docker_compose_paths)
        p = self.trial_paths.trial_dir / "docker-compose-seccomp.json"
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps({"services": {"main": {"security_opt": ["seccomp=unconfined"]}}}))
        # after the task/mounts files, before egress/no-network files
        idx = len(paths) - 1 if len(paths) > 2 else len(paths)
        paths.insert(idx, p)
        return paths
