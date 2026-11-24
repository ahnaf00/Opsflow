# DEV environment: one Ubuntu VM running single-node K3s and Jenkins.
# Rebuild: vagrant destroy -f && vagrant up   (no manual steps)

VM_IP     = "192.168.56.10"
VM_CPUS   = 4
VM_MEMORY = 8192   # MB. Raise to 10240+ if Prometheus/Grafana run in this VM (Day 4).

Vagrant.configure("2") do |config|
  config.vm.box      = "bento/ubuntu-22.04"
  config.vm.hostname = "opsflow-dev"
  config.vm.network "private_network", ip: VM_IP

  config.vm.provider "virtualbox" do |vb|
    vb.name   = "opsflow-dev-sirius"
    vb.cpus   = VM_CPUS
    vb.memory = VM_MEMORY
  end

  config.vm.provision "shell", path: "provisioning/bootstrap.sh"
  config.vm.provision "shell", path: "provisioning/k3s.sh", env: { "NODE_IP" => VM_IP }
  config.vm.provision "shell", path: "provisioning/docker.sh"
  config.vm.provision "shell", path: "provisioning/jenkins.sh",
    env: { "JENKINS_ADMIN_PASSWORD" => ENV.fetch("JENKINS_ADMIN_PASSWORD", "") }
end