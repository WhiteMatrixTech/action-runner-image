# Only downloads tools; an LTS release keeps apt-get working (25.10 reached end of
# life in July 2026).
FROM ubuntu:24.04 AS builder

# Install required system packages and dependencies
#ADD ./install_packages /install_packages
#RUN chmod +x /install_packages
#RUN ./install_packages ca-certificates curl procps sudo unzip curl
RUN export DEBIAN_FRONTEND=noninteractive
RUN apt-get update
RUN apt-get install -y --no-install-recommends ca-certificates curl procps sudo unzip
RUN rm -rf /var/lib/apt/lists/*

# "Install" kubectl
RUN curl -L https://dl.k8s.io/release/v1.24.0/bin/linux/amd64/kubectl > /usr/bin/kubectl && \
    chmod +x /usr/bin/kubectl

# install the aws-iam-authenticator
RUN curl -o aws-iam-authenticator https://amazon-eks.s3.us-west-2.amazonaws.com/1.15.10/2020-02-22/bin/linux/amd64/aws-iam-authenticator && \
    chmod +x ./aws-iam-authenticator && mv ./aws-iam-authenticator /usr/local/bin/

# Download Helm
RUN curl -L https://get.helm.sh/helm-v3.7.1-linux-amd64.tar.gz | tar -xz && \
    mv linux-amd64/helm /usr/local/bin/ && \
    rm -rf linux-amd64

# Install Argocd cli
RUN curl -L https://cd.apps.matrixlabs.org/download/argocd-linux-amd64  > /usr/bin/argocd && \
    chmod +x /usr/bin/argocd

# Pinned runner version. GitHub makes an older runner update itself when a job
# starts (about a minute per new runner pod, and an ephemeral pod is new for every
# job), so bump this tag when GitHub releases a runner and rebuild. Tags:
# https://github.com/actions/actions-runner-controller/pkgs/container/actions-runner-controller%2Factions-runner
FROM ghcr.io/actions-runner-controller/actions-runner-controller/actions-runner:v2.338.2-ubuntu-24.04
LABEL maintainer "lwnmengjing  <lwnmengjing@qq.com>"

RUN sudo apt update -y && sudo apt-get install -y gettext wget && \
    sudo apt-get install -y apt-transport-https ca-certificates gnupg

COPY --from=builder /usr/local/bin/helm /usr/local/bin/
COPY --from=builder /usr/bin/kubectl /usr/local/bin/
COPY --from=builder /usr/local/bin/aws-iam-authenticator /usr/local/bin/
COPY --from=builder /usr/bin/argocd /usr/local/bin/
# install gcloud cli
RUN echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" | \ 
    sudo tee -a /etc/apt/sources.list.d/google-cloud-sdk.list
RUN curl https://packages.cloud.google.com/apt/doc/apt-key.gpg | sudo apt-key --keyring /usr/share/keyrings/cloud.google.gpg add -
RUN sudo apt-get update && sudo apt-get install -y google-cloud-cli && sudo apt-get install -y vim

RUN /usr/local/bin/kubectl -h
RUN sudo apt-get update && sudo apt-get install -y python3 python3-pip \
    && sudo rm -rf /var/lib/apt/lists/*
RUN pip3 install --break-system-packages awscli aws-sam-cli
RUN /usr/local/bin/aws-iam-authenticator -h

# Install GitHub CLI (gh) — explicitly, not relying on the upstream base
# image. The base `actions-runner:latest` previously bundled gh; an upstream
# rebuild dropped it, which broke world3-routerlink tag.yml's hotfix
# compensating check (`gh api ...` -> exit 127 "gh: command not found").
# Pin nothing extra: install the latest stable gh from the official apt repo.
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg \
    && sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
    && sudo apt-get update && sudo apt-get install -y gh \
    && sudo rm -rf /var/lib/apt/lists/* \
    && gh --version
